#!/usr/bin/env node
// Counts non-blank, non-AGPL-header lines in the handwritten sources.
// Usage: node tools/loc-count.js [git-rev]   (no rev = working tree)
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const AREAS = ['lib', 'test', 'web_ui/src'];
const EXCLUDE = [/\.g\.dart$/, /\.freezed\.dart$/, /\.g\.ts$/, /\.gen\.tsx?$/];

function stripHeader(lines) {
  // The AGPL block is the leading run of comment lines; keep counting it out.
  let i = 0;
  while (i < lines.length && lines[i].trim().startsWith('//')) i++;
  return lines.slice(i);
}

function countText(text) {
  const lines = stripHeader(text.split(/\r?\n/));
  let n = 0;
  for (const l of lines) if (l.trim() !== '') n++;
  return n;
}

const rev = process.argv[2];
let files;
if (rev) {
  const out = execSync(`git ls-tree -r --name-only ${rev} -- ${AREAS.join(' ')}`, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  files = out.split(/\r?\n/).filter(Boolean);
} else {
  files = [];
  for (const area of AREAS) {
    const walk = (d) => {
      for (const e of fs.readdirSync(d, { withFileTypes: true })) {
        const p = path.join(d, e.name).replace(/\\/g, '/');
        if (e.isDirectory()) walk(p);
        else files.push(p);
      }
    };
    walk(area);
  }
}
const per = { lib: 0, test: 0, 'web_ui/src': 0 };
const perFiles = { lib: 0, test: 0, 'web_ui/src': 0 };
let total = 0, totalFiles = 0;
for (const f of files) {
  if (EXCLUDE.some((r) => r.test(f))) continue;
  if (!/\.(dart|ts|tsx|js|jsx|css)$/.test(f)) continue;
  let text;
  try {
    text = rev ? execSync(`git show ${rev}:${f}`, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 }) : fs.readFileSync(f, 'utf8');
  } catch (e) { continue; }
  const n = countText(text);
  const area = AREAS.find((a) => f.startsWith(a + '/'));
  per[area] += n; perFiles[area]++; total += n; totalFiles++;
}
console.log(`rev=${rev || 'WORKTREE'}`);
for (const a of AREAS) console.log(`  ${a.padEnd(12)} files=${String(perFiles[a]).padStart(5)} lines=${per[a]}`);
console.log(`  TOTAL        files=${String(totalFiles).padStart(5)} lines=${total}`);
