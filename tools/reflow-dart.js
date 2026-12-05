// Joins wrapped Dart lines up to a target width so a collapsed file keeps the
// branch's line width instead of being re-expanded by `dart format` at 80.
//
// Safe because Dart is whitespace-insensitive outside strings and comments: a
// join only changes meaning if two tokens merge or a line ends inside a literal.
// Both are refused below. Verify with tools/verify-unchanged.js afterwards.
//
// Usage: node tools/reflow-dart.js <file...> [width]   (default width 200)
const fs = require('fs');

const args = process.argv.slice(2);
const widthArg = Number(args[args.length - 1]);
const files = Number.isFinite(widthArg) && args.length > 1 ? args.slice(0, -1) : args;
const WIDTH = Number.isFinite(widthArg) && args.length > 1 ? widthArg : 200;

// Refuses a join when it would merge two tokens or cross a literal boundary.
function joinable(prev, next) {
  const p = prev.replace(/\s+$/, '');
  const n = next.replace(/^\s+/, '');
  if (p === '' || n === '') return false;
  // Never join a line that opens or closes a block comment, or a doc comment.
  if (/\/\/\/?/.test(p) || /\/\/\/?/.test(n)) return false;
  if (/\/\*/.test(p) || /\*\//.test(n)) return false;
  // Never join inside a string: count unescaped quotes on each line.
  const quotes = (s) => (s.match(/(?<!\\)'/g) || []).length + (s.match(/(?<!\\)"/g) || []).length;
  if (quotes(p) % 2 !== 0 || quotes(n) % 2 !== 0) return false;
  // A join merges tokens when both sides end/start with an identifier char.
  const lastChar = p[p.length - 1];
  const firstChar = n[0];
  const idChar = /[A-Za-z0-9_$]/;
  if (idChar.test(lastChar) && idChar.test(firstChar)) return false;
  // Only join a wrapped continuation. Joining at a statement or block boundary
  // (`;`, `}`, `{`) is syntactically legal but reads as two statements on one
  // line, so refuse it and leave the file legible.
  if (/[;{}]\s*$/.test(p)) return false;
  if (/^[;})\]]/.test(n)) return false;
  return true;
}

let changed = 0;
for (const f of files) {
  const src = fs.readFileSync(f, 'utf8');
  const eol = src.includes('\r\n') ? '\r\n' : '\n';
  const lines = src.split(/\r?\n/);
  const out = [];
  let i = 0;
  while (i < lines.length) {
    let line = lines[i];
    const indent = (line.match(/^\s*/)[0]).length;
    // Only reflow body lines; leave top-level and comment-only lines alone.
    if (indent > 0 && line.trim() !== '' && !/^\s*\/\//.test(line)) {
      while (i + 1 < lines.length) {
        const next = lines[i + 1];
        if (next.trim() === '') break;
        if ((next.match(/^\s*/)[0]).length !== indent) break;
        if (!joinable(line, next)) break;
        const candidate = `${line.replace(/\s+$/, '')} ${next.replace(/^\s+/, '')}`;
        if (candidate.length > WIDTH) break;
        line = candidate;
        i++;
      }
    }
    out.push(line);
    i++;
  }
  const next = out.join(eol);
  if (next !== src) {
    fs.writeFileSync(f, next);
    changed++;
    const before = src.split(/\r?\n/).filter((l) => l.trim() !== '').length;
    const after = out.filter((l) => l.trim() !== '').length;
    console.log(`${f}: ${before} -> ${after} non-blank`);
  }
}
console.log(`reflowed ${changed} file(s) to width ${WIDTH}`);
