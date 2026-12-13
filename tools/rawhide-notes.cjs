const {execFileSync} = require('node:child_process');
const {readFileSync, writeFileSync} = require('node:fs');
const {join} = require('node:path');

function publishedNightlies(pages) {
  return pages.flat()
    .filter((release) => !release.draft && release.published_at &&
      release.tag_name.startsWith('nightly-rawhide.'))
    .sort((left, right) => right.published_at.localeCompare(left.published_at) ||
      right.id - left.id);
}

function shownBullets(nightlies, currentTag) {
  const shown = new Set();
  for (const release of nightlies) {
    // Republishing a tag should retain the notes on that release.
    if (release.tag_name === currentTag) continue;
    for (const line of (release.body ?? '').split(/\r?\n/)) {
      if (line.startsWith('- ')) shown.add(line.trimEnd());
    }
  }
  return shown;
}

function unreleasedRange(lines) {
  const heading = lines.indexOf('## Unreleased');
  if (heading === -1) throw new Error('docs/Rawhide.md needs a ## Unreleased heading');
  const next = lines.findIndex((line, index) => index > heading && line.startsWith('## '));
  return [heading + 1, next === -1 ? lines.length : next];
}

function notesForRelease(source, nightlies, currentTag) {
  const lines = source.split(/\r?\n/);
  const [start, end] = unreleasedRange(lines);
  const shown = shownBullets(nightlies, currentTag);
  return lines.slice(start, end)
    .filter((line) => line.startsWith('- ') && !shown.has(line.trimEnd()))
    .join('\n');
}

function rotateNotes(source, nightlies) {
  const latestTag = nightlies[0]?.tag_name;
  if (!latestTag) return source;

  const lines = source.split(/\r?\n/);
  const [start, end] = unreleasedRange(lines);
  const shown = shownBullets(nightlies);
  const remaining = lines.slice(start, end).filter((line) => !shown.has(line.trimEnd()));
  const intro = lines.slice(0, start).map((line) => line.startsWith('Last shipped nightly: ')
    ? 'Last shipped nightly: ' + '`' + latestTag + '`'
    : line);
  return [...intro, ...remaining, ...lines.slice(end)].join(source.includes('\r\n') ? '\r\n' : '\n');
}

function main([mode, ...args]) {
  const repo = process.env.GITHUB_REPOSITORY;
  if (!repo) throw new Error('Set GITHUB_REPOSITORY to the repository that publishes Rawhide');
  const pages = JSON.parse(execFileSync('gh', [
    'api', '--paginate', '--slurp', 'repos/' + repo + '/releases?per_page=100',
  ], {encoding: 'utf8', maxBuffer: 32 * 1024 * 1024}));
  const nightlies = publishedNightlies(pages);
  if (mode === 'latest') {
    if (nightlies.length) console.log(nightlies[0].tag_name);
    return;
  }

  const file = join(__dirname, '..', 'docs', 'Rawhide.md');
  const source = readFileSync(file, 'utf8');
  if (mode === 'publish') {
    process.stdout.write(notesForRelease(source, nightlies, args[0]));
    return;
  }
  if (mode !== 'rotate') throw new Error('Expected latest, publish, or rotate');

  const dryRun = args[0] === '--dry-run';
  const requestedTag = args[dryRun ? 1 : 0];
  if (requestedTag && !nightlies.some((release) => release.tag_name === requestedTag)) {
    throw new Error('Requested Rawhide nightly is not published: ' + requestedTag);
  }
  const rotated = rotateNotes(source, nightlies);
  if (dryRun) process.stdout.write(rotated);
  else if (rotated !== source) writeFileSync(file, rotated);
}

if (require.main === module) main(process.argv.slice(2));
module.exports = {publishedNightlies, notesForRelease, rotateNotes};
