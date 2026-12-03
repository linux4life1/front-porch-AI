#!/usr/bin/env node
// Purges full-line `//` comments from web sources, keeping the leading licence
// block and the directives eslint/tsc read. Block comments are tracked but
// never removed (JSX `{/* ... */}` carries structure).
const fs = require('fs');
const path = require('path');

const KEEP = /^\s*\/\/\s*(eslint|@ts-|prettier-ignore|@vitest|@jest|istanbul|#region|TODO\()/;

function purge(text) {
  const lines = text.split(/\r?\n/);
  let start = 0;
  while (start < lines.length && lines[start].trim().startsWith('//')) start++;
  const out = lines.slice(0, start);
  let inTemplate = false;
  let inBlock = false;
  for (let i = start; i < lines.length; i++) {
    const line = lines[i];
    const t = line.trim();
    if (!inTemplate && !inBlock && t.startsWith('//')) {
      if (KEEP.test(line)) out.push(line);
      continue;
    }
    out.push(line);
    for (let j = 0; j < line.length; j++) {
      const c = line[j];
      if (inBlock) { if (c === '*' && line[j + 1] === '/') { inBlock = false; j++; } continue; }
      if (inTemplate) {
        if (c === '\\') { j++; continue; }
        if (c === '`') inTemplate = false;
        continue;
      }
      if (c === '`') { inTemplate = true; continue; }
      if (c === '/' && line[j + 1] === '/') break;
      if (c === '/' && line[j + 1] === '*') { inBlock = true; j++; continue; }
      if (c === "'" || c === '"') {
        const q = c;
        j++;
        while (j < line.length) { if (line[j] === '\\') { j += 2; continue; } if (line[j] === q) break; j++; }
      }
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
      if (!/\.(ts|tsx|js|jsx|css)$/.test(p)) continue;
      const raw = fs.readFileSync(p, 'utf8');
      const next = purge(raw);
      if (next.join('\n') !== raw) {
        fs.writeFileSync(p, next.join('\n'));
        changed++; removed += raw.split(/\r?\n/).length - next.length;
      }
    }
  };
  walk(dir);
}
console.log(`files=${changed} lines=${removed}`);
