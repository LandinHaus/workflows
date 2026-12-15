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

const clean = (text) =>
  text
    .replace(/ \(\[[0-9a-f]{7,40}\]\([^)\s]*\/commit\/[0-9a-f]{7,40}\)\)/g, '')
    .replace(/\]\((https:\/\/[^)\s]+)\/issues\/(\d+)\)/g, ']($1/pull/$2)');
const key = (text) => /\[#(\d+)\]/.exec(text)?.[1] ?? text;
const marked = breaking.map((e) => clean(e.text)).map((t) => (t.startsWith('**Breaking:** ') ? t : `**Breaking:** ${t}`));
const seen = new Set(marked.map(key));
const rest = other.map((e) => clean(e.text)).filter((t) => !seen.has(key(t)) && seen.add(key(t)));
process.stdout.write([...marked, ...rest].map((t) => `* ${t}\n`).join(''));
