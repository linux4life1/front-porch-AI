#!/usr/bin/env node
// Purges full-line `//` comments that restate code, keeping the AGPL header
// block and the comment markers the lints read. Usage: node tools/purge-comments.js <dir>...
const fs = require('fs');
const path = require('path');

const KEEP = /^\s*\/\/\s*(ignore:|ignore_for_file:|theme-keep:|io-ok:|coverage:ignore|dart format|cSpell:|@dart|part of|library |flutter_|analyzer)/;

function stripHeaderEnd(lines) {
  let i = 0;
  while (i < lines.length && lines[i].trim().startsWith('//')) i++;
  return i;
}

function purge(lines) {
  const out = [];
  const start = stripHeaderEnd(lines);
  out.push(...lines.slice(0, start));
  let state = 'code'; // code | triple1 | triple2 | block
  let quote = '';
  for (let idx = start; idx < lines.length; idx++) {
    const line = lines[idx];
    const trimmed = line.trim();
    if (state === 'code') {
      if (trimmed.startsWith('//')) {
        if (KEEP.test(line)) out.push(line);
        continue;
      }
      if (trimmed.startsWith('/*')) {
        // Single-line block comment: drop it unless it carries a marker.
        if (trimmed.includes('*/')) {
          if (!KEEP.test(line.replace(/^\s*\/\*+/, '//'))) continue;
        }
      }
      out.push(line);
    } else {
      out.push(line);
    }
    // Advance the scanner state across this line.
    let i = 0;
    const n = line.length;
    while (i < n) {
      if (state === 'triple1' || state === 'triple2') {
        const q = state === 'triple1' ? "'" : '"';
        if (line[i] === '\\') { i += 2; continue; }
        if (line.startsWith(q.repeat(3), i)) { state = 'code'; i += 3; continue; }
        i++;
        continue;
      }
      if (state === 'block') {
        if (line.startsWith('*/', i)) { state = 'code'; i += 2; continue; }
        i++;
        continue;
      }
      // code
      if (line.startsWith('//', i)) break;
      if (line.startsWith('/*', i)) { state = 'block'; i += 2; continue; }
      const c = line[i];
      if (c === "'" || c === '"') {
        const triple = line.startsWith(c.repeat(3), i);
        if (triple) { state = c === "'" ? 'triple1' : 'triple2'; i += 3; continue; }
        // single-line string: skip to its close
        let j = i + 1;
        while (j < n) {
          if (line[j] === '\\') { j += 2; continue; }
          if (line[j] === c) { j++; break; }
          j++;
        }
        i = j;
        continue;
      }
      i++;
    }
  }
  return out;
}

let changed = 0, removed = 0;
for (const dir of process.argv.slice(2)) {
  const walk = (d) => {
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      const p = path.join(d, e.name);
      if (e.isDirectory()) { walk(p); continue; }
      if (!p.endsWith('.dart')) continue;
      const raw = fs.readFileSync(p, 'utf8');
      const lines = raw.split(/\r?\n/);
      const next = purge(lines);
      if (next.length !== lines.length) {
        fs.writeFileSync(p, next.join('\n'));
        changed++; removed += lines.length - next.length;
      }
    }
  };
  walk(dir);
}
console.log(`files changed=${changed} lines removed=${removed}`);
