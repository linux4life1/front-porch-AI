const assert = require('node:assert/strict');
const test = require('node:test');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const script = path.join(__dirname, 'stable-release.sh');
const tag = 'v1.8.1';
const sha = '1'.repeat(40);
const next = '2'.repeat(40);
const title = tag + ' — A safe release';
const body = '\n- Release notes for this tag.';
const names = [
  'Front_Porch_AI-Linux.AppImage', 'Front_Porch_AI-Linux.deb',
  'Front_Porch_AI-Linux.rpm', 'Front_Porch_AI_Linux.tar.gz',
  'Front_Porch_AI_Setup.exe', 'Front_Porch_AI.pkg',
];

// Offline orchestration contract: run the real workflow script against a local
// command recorder, never GitHub. The recorder models only documented gh
// command results and checks what would be mutated; these tests cannot certify
// a real upload or subscriber notification.
function recorder() {
  const fs = require('node:fs');
  const assert = require('node:assert/strict');
  const file = process.env.RELEASE_TEST_STATE;
  const s = JSON.parse(fs.readFileSync(file, 'utf8'));
  const a = process.argv.slice(2);
  const read = flag => a[a.indexOf(flag) + 1];
  const save = () => fs.writeFileSync(file, JSON.stringify(s));
  const mut = op => { s.operations.push(op); save(); };
  const fail = text => { save(); console.error(text); process.exit(1); };
  const out = value => { save(); console.log(typeof value === 'string' ? value : JSON.stringify(value)); };
  const actualSha = s.tagObject?.type === 'tag' ? s.annotatedSha : s.tagObject?.sha;

  if (a[0] === 'api') {
    const endpoint = a.find(x => x.startsWith('repos/'));
    if (endpoint.includes('/commits/')) return out(s.targetSha);
    if (endpoint.includes('/git/ref/tags/')) {
      if (!s.tagObject) return fail('gh: Not Found (HTTP 404)');
      return out({ object: s.tagObject });
    }
    if (endpoint.includes('/git/tags/')) return out({ type: 'commit', sha: s.annotatedSha });
    if (endpoint.endsWith('/git/refs')) {
      assert.equal(s.tagObject, null, 'tag creation must not replace an existing ref');
      assert(a.includes('ref=refs/tags/' + s.tag));
      s.tagObject = { type: 'commit', sha: s.targetSha };
      return mut('create-tag');
    }
    if (endpoint.includes('/git/refs/tags/') && a.includes('PATCH')) {
      assert(s.release?.isDraft, 'only draft tags may be retargeted');
      assert(a.includes('force=true'));
      s.tagObject = { type: 'commit', sha: s.targetSha };
      return mut('retarget-draft');
    }
    return fail('unknown API endpoint ' + endpoint);
  }

  assert.equal(a[0], 'release');
  assert.equal(a[2], s.tag);
  if (a[1] === 'view') {
    if (s.failView) return fail('gh: API rate limit exceeded (HTTP 403)');
    if (!s.release) return fail('release not found');
    return out(s.release);
  }
  if (a[1] === 'create') {
    assert.equal(s.release, null);
    assert(a.includes('--draft'), 'release creation must be a draft');
    assert(a.includes('--verify-tag') && actualSha, 'real tag required');
    if (s.failCreate) return fail('creation failed');
    s.release = { id: 'id-1', tagName: s.tag, name: read('--title'),
      isDraft: true, body: read('--notes'), assets: [] };
    return mut('create-draft');
  }

  assert(s.release?.isDraft, 'must not edit/upload on an already public release');
  if (a[1] === 'edit' && a.includes('--notes-file')) {
    assert(!a.includes('--title'), 'preserve human-chosen title');
    s.release.body = fs.readFileSync(read('--notes-file'), 'utf8');
    if (s.wrongBody) s.release.body = 'Wrong notes';
    return mut('stage-notes');
  }
  if (a[1] === 'upload') {
    assert(a.includes('--clobber'));
    const files = a.slice(3, a.indexOf('--repo'));
    assert.equal(files.length, 6);
    if (s.failUpload) return fail('upload failed');
    s.release.assets = files.map(name => ({
      name, size: fs.statSync(name).size, state: 'uploaded'
    }));
    if (s.missingRemote) s.release.assets.pop();
    if (s.smallRemote) s.release.assets[0].size = 1;
    if (s.wrongSize) s.release.assets[0].size += 42;
    if (s.notUploaded) s.release.assets[0].state = 'starter';
    if (s.moveDuringUpload) s.tagObject = { type: 'commit', sha: s.moveDuringUpload };
    return mut('upload-assets');
  }
  if (a[1] === 'edit' && a.includes('--draft=false')) {
    assert(a.includes('--verify-tag'));
    assert.equal(s.release.body, s.expectedBody, 'cannot publish wrong changelog');
    assert.equal(s.release.assets.length, 6, 'cannot publish incomplete assets');
    for (const asset of s.release.assets) {
      assert.equal(asset.state, 'uploaded');
      assert(asset.size >= 1000000);
      assert.equal(asset.size, fs.statSync(asset.name).size);
    }
    assert.equal(actualSha, s.buildSha, 'cannot publish files for moved tag');
    s.release.isDraft = false;
    return mut('publish');
  }
  return fail('unknown gh command ' + a.join(' '));
}

function fixture(t, state = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fpai-release-contract-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const statePath = path.join(dir, 'state.json');
  const write = s => fs.writeFileSync(statePath, JSON.stringify(s));
  const read = () => JSON.parse(fs.readFileSync(statePath));
  const set = change => write({ ...read(), ...change });
  write({ tag, targetSha: sha, buildSha: sha, expectedBody: body, tagObject: null,
    release: null, operations: [], ...state });
  fs.writeFileSync(path.join(dir, 'gh'), '#!/usr/bin/env node\n(' + recorder.toString() + ')();\n',
    { mode: 0o755 });
  fs.mkdirSync(path.join(dir, 'docs'));
  const notes = text => fs.writeFileSync(path.join(dir, 'docs', 'main.md'), text);
  notes('# What\'s New\n\n## ' + title + '\n' + body + '\n\n## v1.8.0\n- Previous release');
  for (const [i, filename] of names.entries()) {
    fs.closeSync(fs.openSync(path.join(dir, filename), 'w'));
    fs.truncateSync(path.join(dir, filename), 1000000 + i);
  }
  const run = (mode, env = {}) => spawnSync('bash', [script, mode], {
    cwd: dir, encoding: 'utf8',
    env: { PATH: dir + path.delimiter + process.env.PATH,
      RELEASE_TEST_STATE: statePath, GITHUB_REPOSITORY: 'test/repo',
      RELEASE_TAG: tag, RELEASE_TITLE: title, RELEASE_TARGET: sha,
      RELEASE_COMMIT: sha, ...env },
  });
  return { dir, read, set, notes, run };
}

function ok(r) { assert.equal(r.status, 0, r.stdout + '\n' + r.stderr); }
function bad(r, reason) { assert.notEqual(r.status, 0); assert.match(r.stderr, reason); }

test('cut creates real tag before titled draft and reuses both unchanged', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  let s = f.read();
  assert.deepEqual(s.operations, ['create-tag', 'create-draft']);
  assert.equal(s.tagObject.sha, sha);
  assert.equal(s.release.name, title);
  assert(s.release.isDraft);
  ok(f.run('cut', { RELEASE_TITLE: 'ignored retry title' }));
  s = f.read();
  assert.deepEqual(s.operations, ['create-tag', 'create-draft']);
  assert.equal(s.release.name, title);
});

test('cut retry after tag creation but draft error reuses existing real tag', t => {
  const f = fixture(t, { failCreate: true });
  bad(f.run('cut'), /creation failed/);
  assert.deepEqual(f.read().operations, ['create-tag']);
  assert.equal(f.read().release, null);
  f.set({ failCreate: false });
  ok(f.run('cut'));
  assert.deepEqual(f.read().operations, ['create-tag', 'create-draft']);
  assert(f.read().release.isDraft);
});

test('cut retarget permission is explicit, draft-only, and preserves title', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  f.set({ targetSha: next });
  bad(f.run('cut'), /only an existing draft can be explicitly retargeted/);
  assert.equal(f.read().tagObject.sha, sha);
  ok(f.run('cut', { RELEASE_TARGET: next, RELEASE_RETARGET_DRAFT: 'true' }));
  const s = f.read();
  assert.equal(s.tagObject.sha, next);
  assert.equal(s.release.name, title);
  assert(s.release.isDraft);
  assert.deepEqual(s.operations, ['create-tag', 'create-draft', 'retarget-draft']);
});

test('cut can reuse an annotated tag and will not retarget tag without a draft', t => {
  const f = fixture(t, { tagObject: { type: 'tag', sha: '3'.repeat(40) }, annotatedSha: sha });
  f.set({ targetSha: next });
  bad(f.run('cut', { RELEASE_RETARGET_DRAFT: 'true' }), /only an existing draft/);
  assert.deepEqual(f.read().operations, []);
  f.set({ targetSha: sha });
  ok(f.run('cut'));
  assert.deepEqual(f.read().operations, ['create-draft']);
  assert.equal(f.read().tagObject.type, 'tag');
});

test('publish keeps titled draft private until matching notes and all six installers verified, then is idempotent', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  ok(f.run('publish'));
  const expected = ['create-tag', 'create-draft', 'stage-notes', 'upload-assets', 'publish'];
  let s = f.read();
  assert.deepEqual(s.operations, expected);
  assert.equal(s.release.body, body);
  assert.equal(s.release.name, title);
  assert.equal(s.release.assets.length, 6);
  assert.equal(s.release.isDraft, false);
  s.release.body += '\n\nMaintainer credit.';
  f.set({ release: s.release });
  ok(f.run('publish'));
  ok(f.run('cut'));
  assert.deepEqual(f.read().operations, expected);
  assert.equal(f.read().release.body, body + '\n\nMaintainer credit.');
  f.set({ targetSha: next });
  bad(f.run('cut', { RELEASE_RETARGET_DRAFT: 'true' }), /already public/);
  assert.equal(f.read().tagObject.sha, sha);
  assert.deepEqual(f.read().operations, expected);
});

test('direct tag push creates draft using notes heading title, never a public shell', t => {
  const f = fixture(t, { tagObject: { type: 'commit', sha } });
  ok(f.run('publish'));
  assert.deepEqual(f.read().operations, ['create-draft', 'stage-notes', 'upload-assets', 'publish']);
  assert.equal(f.read().release.name, title);
  assert.equal(f.read().release.isDraft, false);
});

test('missing, blank or stale changelog stops before upload and keeps draft private', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  const p = path.join(f.dir, 'docs', 'main.md');
  fs.unlinkSync(p);
  bad(f.run('publish'), /No release notes file/);
  f.notes('## ' + title + '\n\n   \n');
  bad(f.run('publish'), /No release notes found/);
  f.notes('## v1.8.0 — previous\n- Not this release.\n## ' + title + '\n- Correct but not first.');
  bad(f.run('publish'), /First section.*not for/);
  assert.deepEqual(f.read().operations, ['create-tag', 'create-draft']);
  assert(f.read().release.isDraft);
});

test('missing or undersized build artifact cannot be hidden by old draft assets', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  const p = path.join(f.dir, names[3]);
  let s = f.read();
  s.release.assets = names.map(name => ({ name, size: 1200000, state: 'uploaded' }));
  f.set({ release: s.release });
  fs.unlinkSync(p);
  bad(f.run('publish'), /Build artifact MISSING/);
  fs.writeFileSync(p, 'bad');
  bad(f.run('publish'), /Build artifact SUSPICIOUSLY SMALL/);
  assert.deepEqual(f.read().operations, ['create-tag', 'create-draft']);
  assert(f.read().release.isDraft);
});

test('failed upload or wrong/missing remote assets and notes never publish; a corrected retry can', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  for (const [key, reason] of [
    ['failUpload', /upload failed/], ['missingRemote', /Release asset MISSING/],
    ['smallRemote', /Release asset SUSPICIOUSLY SMALL/], ['wrongSize', /size differs/],
    ['notUploaded', /not uploaded/], ['wrongBody', /release notes did not verify/],
  ]) {
    f.set({ [key]: true });
    bad(f.run('publish'), reason);
    f.set({ [key]: false });
    assert(f.read().release.isDraft);
    assert(!f.read().operations.includes('publish'));
  }
  ok(f.run('publish'));
  assert.equal(f.read().release.isDraft, false);
  assert.equal(f.read().operations.filter(op => op === 'publish').length, 1);
});

test('tag moving before or during staging fails closed, and read errors do not create drafts', t => {
  const f = fixture(t);
  f.set({ failView: true });
  bad(f.run('cut'), /Could not determine release state/);
  assert.deepEqual(f.read().operations, []);
  f.set({ failView: false });
  ok(f.run('cut'));
  f.set({ tagObject: { type: 'commit', sha: next } });
  bad(f.run('publish'), /Tag .* no longer points/);
  f.set({ tagObject: { type: 'commit', sha }, moveDuringUpload: next });
  bad(f.run('publish'), /Tag .* no longer points/);
  assert(!f.read().operations.includes('publish'));
  assert(f.read().release.isDraft);
});

test('public incomplete release fails without any attempt to re-draft, edit or upload', t => {
  const f = fixture(t);
  ok(f.run('cut'));
  ok(f.run('publish'));
  let s = f.read();
  s.release.assets.pop();
  f.set({ release: s.release });
  bad(f.run('publish'), /Release asset MISSING/);
  assert.deepEqual(f.read().operations, ['create-tag', 'create-draft', 'stage-notes', 'upload-assets', 'publish']);
  assert.equal(f.read().release.isDraft, false);
});

test('workflows call the tested entry points, serialize by tag and gate publication on builds', () => {
  const root = path.resolve(__dirname, '..');
  const cut = fs.readFileSync(path.join(root, '.github/workflows/cut-release.yml'), 'utf8');
  const build = fs.readFileSync(path.join(root, '.github/workflows/release.yml'), 'utf8');
  assert.match(cut, /group: stable-release-\$\{\{ inputs\.tag \}\}/);
  assert.match(build, /group: stable-release-\$\{\{ github\.ref_name \}\}/);
  assert.match(cut, /run: bash tools\/stable-release\.sh cut/);
  const publish = build.slice(build.indexOf('  publish-release:'), build.indexOf('  publish-apt:'));
  assert.match(publish, /needs: release/);
  assert.match(publish, /if: startsWith\(github\.ref, 'refs\/tags\/'\)/);
  assert.match(publish, /bash tools\/stable-release\.sh publish/);
  assert.match(build, /needs: \[release, publish-release\]/);
});
