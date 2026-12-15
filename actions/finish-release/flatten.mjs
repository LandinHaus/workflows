// Reads release-please's notes of one version on stdin and prints them as one flat list: the breaking changes first,
// each marked, then every other entry once. Headings and commit links go; each entry keeps the link to its pull request.
import { readFileSync } from 'node:fs';

const breaking = [];
const other = [];
let list = other;
let entry;
for (const line of readFileSync(0, 'utf8').split('\n')) {
  if (line.startsWith('#')) {
    list = line.includes('BREAKING CHANGES') ? breaking : other;
    entry = undefined;
  } else if (line.startsWith('* ')) {
    entry = { text: line.slice(2) };
    list.push(entry);
  } else if (line.trim() && entry) {
    entry.text += `\n  ${line.trim()}`;
  }
}

// The squash title's suffix, "(#<n>)", ends a line once the commit link is gone, before the ", refs" links of a
// "Fixes #<n>" footer.
const SUFFIX = /\(\[#(\d+)\]\((\S+?)\/(?:issues|pull)\/\1\)\)(?=(?:, refs .*)?$)/m;
const clean = (text) =>
  text
    .replace(/ \(\[[0-9a-f]{7,40}\]\([^)\s]*\/commit\/[0-9a-f]{7,40}\)\)/g, '')
    .replace(SUFFIX, '([#$1]($2/pull/$1))');
const mark = (text) => (text.startsWith('**Breaking:** ') ? text : `**Breaking:** ${text}`);
const seen = new Set();
const entries = [...breaking.map((e) => mark(clean(e.text))), ...other.map((e) => clean(e.text))].filter((text) => {
  const key = SUFFIX.exec(text)?.[1] ?? text;
  return !seen.has(key) && seen.add(key);
});
process.stdout.write(entries.map((text) => `* ${text}\n`).join(''));
