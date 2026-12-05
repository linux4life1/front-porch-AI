// Compares each tracked Dart file's HEAD token stream (comments + whitespace
// removed, trailing commas normalized) with the working tree, to prove a
// comment/format pass changed no code.
const fs = require('fs');
const cp = require('child_process');

function tokens(src) {
  let out = '';
  let i = 0;
  const n = src.length;
  const blank = (c) => c === ' ' || c === '\n' || c === '\r' || c === '\t';
  const ident = (c) => c !== undefined && /[A-Za-z0-9_$]/.test(c);
  while (i < n) {
    const c = src[i];
    if (c === '/' && src[i + 1] === '/') {
      while (i < n && src[i] !== '\n') i++;
      continue;
    }
    if (c === '/' && src[i + 1] === '*') {
      i += 2;
      let depth = 1;
      while (i < n && depth > 0) {
        if (src[i] === '/' && src[i + 1] === '*') { depth++; i += 2; continue; }
        if (src[i] === '*' && src[i + 1] === '/') { depth--; i += 2; continue; }
        i++;
      }
      continue;
    }
    if (c === "'" || c === '"') {
      const q = c;
      const raw = src[i - 1] === 'r' && !ident(src[i - 2]);
      const triple = src[i + 1] === q && src[i + 2] === q;
      const len = triple ? 3 : 1;
      out += src.substr(i, len);
      i += len;
      while (i < n) {
        if (!raw && src[i] === '\\') { out += src.substr(i, 2); i += 2; continue; }
        if (triple && src[i] === q && src[i + 1] === q && src[i + 2] === q) {
          out += q.repeat(3); i += 3; break;
        }
        if (!triple && src[i] === q) { out += q; i++; break; }
        if (!blank(src[i])) out += src[i];
        i++;
      }
      continue;
    }
    if (!blank(c)) out += c;
    i++;
  }
  return out.replace(/,(?=[)\]])/g, '').replace(/,(?=\})/g, '');
}

const files = cp.execSync('git ls-files lib test', { encoding: 'utf8' }).split(/\r?\n/).filter((f) => f.endsWith('.dart'));
let bad = 0, skipped = 0;
for (const f of files) {
  let head;
  try {
    head = cp.execSync(`git show HEAD:${f}`, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] });
  } catch (e) { skipped++; continue; }
  const now = fs.readFileSync(f, 'utf8');
  if (tokens(head) !== tokens(now)) { bad++; console.log('CHANGED', f); }
}
console.log(`checked=${files.length - skipped} token-changed=${bad} notInHead=${skipped}`);
