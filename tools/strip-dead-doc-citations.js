// Strips citations to design docs that are no longer in docs/design/, keeping
// the rest of the comment. A citation that leaves a comment line empty removes
// the line, so the dead pointer costs nothing.
//
// Usage: node tools/strip-dead-doc-citations.js [files...]   (no args = scan the tree)
const { execSync } = require('child_process');
const fs = require('fs');

const DEAD = new Set([
  'sidecar-retirement', 'prompt-state-injection', 'story-calendar', 'journal-memory',
  'feature-independence', 'living-worlds', 'pockets-and-preferences',
  'god-file-elimination', 'folder-groups',
]);

// The citation, with the section markers that usually ride along, plus any
// parentheses or "Design:" lead-in wrapping it.
const CITE = /\s*(?:\(\s*)?(?:design:\s*|Design:\s*|docs\/design\/)?((?:docs\/design\/)?[a-z-]+\.md)(?:\s*§[\d.]+)?(?:\s*(?:Rev\.\d+|Part\s*\d+|phase\s*\d+))?(?:\s*,\s*(?:phase\s*\d+(?:\s*step\s*[^)]*)?))?(\s*\))?/gi;

function isDeadDoc(name) {
  const stem = name.replace(/^(?:docs\/design\/)?/, '').replace(/\.md$/, '');
  return DEAD.has(stem);
}

function strip(line) {
  let out = line;
  // Remove every dead citation on the line.
  out = out.replace(CITE, (whole, doc) => {
    if (!isDeadDoc(doc)) return whole; // a live doc keeps its citation
    // Keep a closing paren only when an opening one is still unmatched.
    const opens = (out.slice(0, out.indexOf(whole)).match(/\(/g) || []).length;
    return '';
  });
  return out;
}

const args = process.argv.slice(2);
let files = args;
if (!files.length) {
  files = execSync('git ls-files', { encoding: 'utf8', maxBuffer: 1 << 26 })
    .split(/\r?\n/)
    .filter((f) => /\.(dart|ts|tsx|css)$/.test(f) && !/\.g\.dart$|\.freezed\.dart$/.test(f));
}

let touched = 0;
let removed = 0;
for (const f of files) {
  if (!fs.existsSync(f)) continue;
  const src = fs.readFileSync(f, 'utf8');
  const eol = src.includes('\r\n') ? '\r\n' : '\n';
  const lines = src.split(/\r?\n/);
  const out = [];
  let changed = 0;
  for (const l of lines) {
    const s = strip(l);
    if (s !== l) {
      changed++;
      // A comment line left with nothing but its marker goes away.
      if (/^\s*(\/\/+|\*|\/\*|\*\/)\s*$/.test(s)) continue;
    }
    out.push(s);
  }
  if (changed) {
    fs.writeFileSync(f, out.join(eol));
    touched++;
    removed += lines.length - out.length;
    console.log(`${f}: ${changed} citation(s), ${lines.length - out.length} line(s) removed`);
  }
}
console.log(`touched ${touched} file(s); removed ${removed} line(s)`);
