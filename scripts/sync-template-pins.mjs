#!/usr/bin/env node
// Syncs action SHA pins (and their trailing version comments) in templates/*.yml to match .github/workflows/*.yml
// at a given git revision. Reads blobs directly via git without checking out the revision, and prints a JSON array
// of { path, contents } (base64) for GitHub's createCommitOnBranch mutation. With --write, also writes updated
// template files into the working tree.
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';

const USES_LINE = /^([ \t]*(?:-[ \t]+)?uses:[ \t]+)([^ @.]+\/[^ @]+)@([0-9a-f]+)([ \t]+#[^\r\n]*)?([ \t]*)(\r?)$/;

const args = process.argv.slice(2);
const write = args.includes('--write');
const positional = args.filter((a) => a !== '--write');
if (positional.length !== 1 || !positional[0] || positional[0].startsWith('-')) {
  console.error('usage: sync-template-pins.mjs <git-ref> [--write]');
  process.exit(2);
}
const ref = positional[0];

const git = (...gitArgs) =>
  execFileSync('git', ['-c', 'core.fsmonitor=false', ...gitArgs], {
    encoding: 'utf8',
    maxBuffer: 16 << 20,
  });

// Direct regular-file children of .github/workflows/ and templates/ ending in .yml.
const entries = git('ls-tree', '-z', ref, '--', '.github/workflows/', 'templates/')
  .split('\0')
  .filter(Boolean)
  .map((entry) => {
    const tab = entry.indexOf('\t');
    const [mode, type] = entry.slice(0, tab).split(' ');
    const file = entry.slice(tab + 1);
    return { mode, type, file };
  })
  .filter(({ type, file }) => type === 'blob' && file.endsWith('.yml'));

const workflowFiles = entries
  .map((e) => e.file)
  .filter((f) => /^\.github\/workflows\/[^/]+\.yml$/.test(f))
  .sort();
const templateFiles = entries
  .map((e) => e.file)
  .filter((f) => /^templates\/[^/]+\.yml$/.test(f))
  .sort();

const repoOf = (actionRef) => {
  const [owner, name] = actionRef.split('/');
  return `${owner}/${name}`;
};

// Collect one canonical SHA (and version comment) per owner/repo from .github/workflows/*.yml.
const pins = new Map();
for (const file of workflowFiles) {
  const content = git('show', `${ref}:${file}`);
  for (const line of content.split('\n')) {
    const match = USES_LINE.exec(line);
    if (!match) continue;
    const [, , actionRef, sha, rawComment = ''] = match;
    const repo = repoOf(actionRef);
    const comment = rawComment.trim();
    const existing = pins.get(repo);
    if (existing) {
      if (existing.sha !== sha) {
        console.error(
          `error: ${repo} is pinned at conflicting SHAs in .github/workflows: ${existing.sha} (${existing.file}) and ${sha} (${file})`,
        );
        process.exit(1);
      }
      if (!existing.comment && comment) existing.comment = comment;
    } else {
      pins.set(repo, { sha, comment, file });
    }
  }
}

const additions = [];
for (const file of templateFiles) {
  const original = git('show', `${ref}:${file}`);
  let changed = false;
  const updated = original
    .split('\n')
    .map((line) => {
      const match = USES_LINE.exec(line);
      if (!match) return line;
      const [, prefix, actionRef, sha, rawComment = '', trailing = '', cr = ''] = match;
      const pin = pins.get(repoOf(actionRef));
      if (!pin || pin.sha === sha) return line;
      changed = true;
      const comment = pin.comment ? ` ${pin.comment}` : rawComment;
      return `${prefix}${actionRef}@${pin.sha}${comment}${trailing}${cr}`;
    })
    .join('\n');

  if (!changed) continue;
  if (write) writeFileSync(file, updated, 'utf8');
  additions.push({
    path: file,
    contents: Buffer.from(updated, 'utf8').toString('base64'),
  });
}

process.stdout.write(`${JSON.stringify(additions)}\n`);
