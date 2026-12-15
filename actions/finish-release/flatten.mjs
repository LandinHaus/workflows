// Reads release-please's notes of one version on stdin and prints them as one flat list: the breaking changes first,
// each marked, then every other entry once. Headings and commit links go; each entry keeps the link to its pull request.
// Arguments, both optional: a JSON array of the release's commit messages, and the repository URL. A BREAKING CHANGE
// footer's note carries no pull request link; with them it gets the one of the commit whose footer it is.
import { readFileSync } from 'node:fs';

const [commitsFile, repoUrl] = process.argv.slice(2);
const squash = (text) => text.replace(/\s+/g, ' ').trim();
// [text from a BREAKING CHANGE marker to the next marker or the message end, its pull request], newest commit first. A
// commit without a pull request keeps its footers too, so its note uses them up and stays unlinked.
const footers = [];
for (const message of commitsFile ? JSON.parse(readFileSync(commitsFile, 'utf8')) : []) {
  const pr = /\(#(\d+)\)$/.exec(message.split(/\r?\n/)[0].trim())?.[1];
  for (const [, text] of message.matchAll(/BREAKING[ -]CHANGE:([\s\S]*?)(?=BREAKING[ -]CHANGE:|$)/g)) {
    footers.push([squash(text), pr]);
  }
}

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
// release-please builds a footer's note from the footer joined into one line, cut at the first token it reads as the
// next footer, with the scope before it and issue links in it. Each footer links one note, so equal notes of two pull
// requests link both.
const link = (text) => {
  const note = squash(text.replace(/^\*\*[^*]+:\*\* /, '').replace(/\[#(\d+)\]\([^)\s]*\)/g, '#$1'));
  let i = footers.findIndex(([footer]) => footer === note);
  if (i < 0) i = footers.findIndex(([footer]) => footer.startsWith(`${note} `));
  if (i < 0) return text;
  const [[, pr]] = footers.splice(i, 1);
  return pr ? `${text} ([#${pr}](${repoUrl}/pull/${pr}))` : text;
};
const mark = (text) => (text.startsWith('**Breaking:** ') ? text : `**Breaking:** ${text}`);
const seen = new Set();
const entries = [...breaking.map((e) => mark(clean(link(e.text)))), ...other.map((e) => clean(e.text))].filter((text) => {
  const key = SUFFIX.exec(text)?.[1] ?? text;
  return !seen.has(key) && seen.add(key);
});
process.stdout.write(entries.map((text) => `* ${text}\n`).join(''));
