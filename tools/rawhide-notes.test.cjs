const assert = require('node:assert/strict');
const test = require('node:test');
const {publishedNightlies, notesForRelease, rotateNotes} = require('./rawhide-notes.cjs');

const previousTag = 'nightly-rawhide.20261212.aaaaaaa';
const latestTag = 'nightly-rawhide.20261212.bbbbbbb';
const notes = [
  'Last shipped nightly: ' + previousTag,
  '## Unreleased',
  '',
  '- New feature X',
  '- New feature Y',
  '- New feature Z',
  '- Mentioned only in a draft',
  '- Mentioned only in a stable release',
  '- Added write-up for Z',
  '',
].join('\n');

function release(id, tag_name, published_at, body, draft = false) {
  return {id, tag_name, created_at: '2026-12-11T00:00:00Z', published_at, body, draft};
}

const history = publishedNightlies([
  [
    release(1, previousTag, '2026-12-12T01:00:00Z', '- New feature X\r\n'),
    release(4, '1.7.2', '2026-12-13T03:00:00Z', '- Mentioned only in a stable release'),
  ],
  [
    release(2, latestTag, '2026-12-12T23:00:00Z', '- New feature Y  \n\n---\n'),
    release(3, 'nightly-rawhide.20261213.ccccccc', null, '- Mentioned only in a draft', true),
  ],
]);

test('a nightly publishes only unsent bullets even if the last rotation was missed', () => {
  assert.equal(history[0].tag_name, latestTag);
  assert.equal(notesForRelease(notes, history, 'nightly-rawhide.20261213.ddddddd'), [
    '- New feature Z',
    '- Mentioned only in a draft',
    '- Mentioned only in a stable release',
    '- Added write-up for Z',
  ].join('\n'));
});

test('cleanup purges all published duplicates and is idempotent', () => {
  const cleaned = rotateNotes(notes.replace(/\n/g, '\r\n'), history);
  assert.equal(cleaned, [
    'Last shipped nightly: ' + '`' + latestTag + '`',
    '## Unreleased',
    '',
    '- New feature Z',
    '- Mentioned only in a draft',
    '- Mentioned only in a stable release',
    '- Added write-up for Z',
    '',
  ].join('\r\n'));
  assert.equal(rotateNotes(cleaned, history), cleaned);
});

test('re-publishing a tag keeps its own notes and filters older notes', () => {
  const body = notesForRelease(notes, history, latestTag);
  assert.match(body, /- New feature Y/);
  assert.doesNotMatch(body, /- New feature X/);
});

test('no published nightlies keeps the queue and new release notes intact', () => {
  assert.equal(rotateNotes(notes, []), notes);
  assert.match(notesForRelease(notes, []), /- New feature X/);
});
