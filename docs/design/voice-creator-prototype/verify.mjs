import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdir, stat } from 'node:fs/promises';
import { join, resolve, sep } from 'node:path';
import { pathToFileURL } from 'node:url';

const require = createRequire(resolve(process.env.PLAYWRIGHT_PACKAGE || 'web_ui/package.json'));
const { chromium, webkit } = require('playwright');
const app = new URL('prototype.html', import.meta.url);
const output = resolve(process.env.VOICE_SCREENSHOTS || 'screenshots');
await mkdir(output, { recursive: true });
const browsers = [await chromium.launch()];
if (process.env.VOICE_WEBKIT) browsers.push(await webkit.launch());
const browser = browsers[0];
const executions = [];
const status = async (page, id, pattern) => {
  await page.waitForFunction(([id, pattern]) => new RegExp(pattern).test(document.getElementById(id).textContent), [id, pattern]);
};
const getState = (page, ...keys) => page.evaluate((keys) => Object.fromEntries(keys.map((key) => [key, window.voicePrototype.state[key]])), keys);
const focus = (page) => page.evaluate(() => document.activeElement?.id);
const el = (page, name) => page.locator('#' + name);
async function open(params = {}, viewport = { width: 1440, height: 960 }, engine = browser) {
  const page = await engine.newPage({ viewport, reducedMotion: 'reduce' });
  const url = new URL(app);
  url.search = new URLSearchParams({ editor: 'edit', open: '1', ...params });
  if (process.env.VOICE_FIXTURES) {
    url.searchParams.set('fixtures', pathToFileURL(resolve(process.env.VOICE_FIXTURES) + sep).href);
  }
  await page.goto(url.href);
  await page.locator('#creator[open]').waitFor();
  return page;
}
async function generate(page, pattern = 'Take ready to audition') {
  await el(page, 'generate').click();
  await status(page, 'generation-status', pattern);
}
async function play(page, kind, stop = true) {
  await el(page, kind).click();
  await status(page, 'playback-status', kind === 'sample' ? 'Playing sample' : 'Playing dialogue');
  assert.equal(await el(page, 'audio').evaluate((audio) => audio.paused), false);
  if (stop) {
    await el(page, 'stop').click();
    await status(page, 'playback-status', 'Playback stopped');
    assert.equal(await el(page, 'audio').evaluate((audio) => audio.paused), true);
    assert.equal(await focus(page), kind);
  }
}
async function stage(page, name) {
  await el(page, 'brief').fill('Quiet confidence, measured pace, a soft edge at the end of a sentence.');
  await generate(page);
  assert(await el(page, 'use').isDisabled());
  await play(page, 'dialogue');
  if (name) await el(page, 'voice-name').fill(name);
  const selected = await page.evaluate(() => {
    const { takes, selected } = window.voicePrototype.state;
    return takes.find((take) => take.id === selected).voiceId;
  });
  await el(page, 'use').click();
  await page.locator('#creator[open]').waitFor({ state: 'hidden' });
  await status(page, 'assignment', 'Pending voice');
  assert.equal(await el(page, 'voice').inputValue(), selected);
  return selected;
}
async function run(name, params, exercise, viewport) {
  const page = await open(params, viewport);
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  try {
    await exercise(page);
    assert.deepEqual(errors, []);
    executions.push(name);
    console.log('PASS', name);
  } finally {
    await page.close();
  }
}
try {
  for (const surface of ['desktop', 'web']) {
    for (const [editor, expected, action] of [
      ['create', 'Use the global voice', 'Create character'], ['edit', 'Savannah', 'Save character'],
      ['review', 'Savannah', 'Save & Finish'], ['scenario', 'Savannah', 'Save character'],
      ['member', 'Savannah', 'Save member'],
    ]) {
      await run(surface + ' ' + editor + ' stages and saves', { editor, surface }, async (page) => {
        assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: expected, pending: '' });
        assert.equal(await el(page, 'commit-help').textContent(), 'Applies when you select ' + action + '.');
        const selected = await stage(page);
        assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: expected, pending: 'Mara’s voice' });
        assert.equal((await getState(page, 'pendingId')).pendingId, selected);
        if (editor === 'review') {
          await el(page, 'portrait-save').click();
          await status(page, 'editor-status', 'Portrait saved');
          await el(page, 'review-back').click();
          assert(await el(page, 'save').isHidden());
          assert.deepEqual(await getState(page, 'saved', 'pendingId'), { saved: expected, pendingId: selected });
          await el(page, 'review-return').click();
          assert.equal(await el(page, 'voice').inputValue(), selected);
        }
        assert.equal(await el(page, 'save').textContent(), action);
        await el(page, 'save').click();
        await status(page, 'editor-status', 'Saved voice · Mara’s voice');
        assert.deepEqual(await getState(page, 'saved', 'pending', 'savedId'), { saved: 'Mara’s voice', pending: '', savedId: selected });
        await el(page, 'voice').selectOption('global');
        await el(page, 'save').click();
        assert.deepEqual(await getState(page, 'saved'), { saved: 'Use the global voice' });
        assert.equal(await el(page, 'voice').locator('option[value=' + selected + ']').count(), 1);
        await el(page, 'voice').selectOption(selected);
        await el(page, 'save').click();
        assert.deepEqual(await getState(page, 'savedId'), { savedId: selected });
      });
    }
  }
  await run('two providers, take selection, Stop and initial voice', {}, async (page) => {
    await el(page, 'brief').fill('é'.repeat(513));
    assert(await el(page, 'generate').isDisabled());
    await status(page, 'brief-hint', '1,024 UTF-8 bytes');
    await el(page, 'brief').fill('Measured with a quiet warmth.');
    await generate(page);
    await play(page, 'sample');
    await play(page, 'dialogue');
    await page.getByRole('radio', { name: /Qwen/ }).check();
    await generate(page, 'New take ready');
    assert.equal(await page.locator('input[name=take]:checked').count(), 1);
    assert.equal(await page.locator('input[name=take]').count(), 2);
    await page.getByRole('radio', { name: /Take 2/ }).check();
    assert(await el(page, 'use').isDisabled());
    await play(page, 'sample');
    await play(page, 'dialogue');
    await el(page, 'use').click();
    await el(page, 'open').click();
    await el(page, 'cancel').click();
    assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: 'Savannah', pending: 'Mara’s voice' });
    await el(page, 'discard').click();
    await status(page, 'editor-status', 'Changes discarded');
    assert.equal(await el(page, 'voice').inputValue(), 'savannah');
    assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: 'Savannah', pending: '' });
  });
  await run('both unavailable leaves existing picker usable', { case: 'unavailable' }, async (page) => {
    await status(page, 'provider-message', 'unavailable on this host');
    assert.equal(await page.getByRole('radio', { checked: true }).count(), 0);
    assert(await el(page, 'generate').isDisabled());
    await el(page, 'cancel').click();
    await el(page, 'voice').selectOption('wyatt');
    await el(page, 'save').click();
    assert.deepEqual(await getState(page, 'saved'), { saved: 'Wyatt' });
  });
  await run('independent missing model and install failure/retry', { case: 'install-error' }, async (page) => {
    assert(await page.getByRole('radio', { name: /Qwen/ }).isChecked());
    await page.getByRole('radio', { name: /MOSS/ }).check();
    await el(page, 'install').click();
    await status(page, 'provider-message', 'Download interrupted');
    await el(page, 'brief').fill('Measured and clear.');
    await status(page, 'provider-message', 'Download interrupted');
    await el(page, 'install').click();
    await page.waitForFunction(() => document.getElementById('moss-state').textContent.startsWith('Ready'));
    await generate(page);
    assert.deepEqual(await getState(page, 'saved'), { saved: 'Savannah' });
  });
  for (const [profile, reason] of [['qwen-only', 'too little available memory'], ['permission', 'Ask the host owner']]) {
    await run('provider reason ' + profile, { case: profile }, async (page) => {
      assert(await page.getByRole('radio', { name: /Qwen/ }).isChecked());
      await page.getByRole('radio', { name: /MOSS/ }).check();
      await status(page, 'provider-message', reason);
      assert(await el(page, 'install').isHidden());
      assert(await el(page, 'generate').isDisabled());
    });
  }
  await run('missing renderer still plays sample, installs and keeps take', { case: 'renderer-missing' }, async (page) => {
    await el(page, 'brief').fill('Measured with a quiet warmth.');
    await generate(page);
    await play(page, 'sample');
    assert(await el(page, 'dialogue').isDisabled());
    assert(await el(page, 'use').isDisabled());
    await el(page, 'install-renderer').click();
    await play(page, 'dialogue');
    assert.equal((await getState(page, 'takes')).takes.length, 1);
    assert.deepEqual(await getState(page, 'saved'), { saved: 'Savannah' });
  });
  await run('generation failure keeps auditioned prior take', { case: 'generation-error' }, async (page) => {
    await el(page, 'brief').fill('Measured with a quiet warmth.');
    await generate(page);
    await play(page, 'dialogue');
    await generate(page, 'Generation failed');
    assert.equal((await getState(page, 'takes')).takes.length, 1);
    assert(await el(page, 'use').isEnabled());
    await generate(page, 'New take ready');
    assert.equal((await getState(page, 'takes')).takes.length, 2);
    assert.deepEqual(await getState(page, 'saved'), { saved: 'Savannah' });
  });
  await run('generation cancel and late result on another private target', { case: 'late', editor: 'member' }, async (page) => {
    await el(page, 'brief').fill('Measured with a quiet warmth.');
    await el(page, 'generate').click();
    assert.equal(await focus(page), 'cancel-job');
    await el(page, 'cancel-job').click();
    await status(page, 'generation-status', 'Generation cancelled');
    await el(page, 'generate').click();
    await page.evaluate(() => window.voicePrototype.switchTarget('member-02', 'Eve'));
    assert.equal(await el(page, 'editor-heading').textContent(), 'Edit Eve · Harbor Group');
    assert.equal(await el(page, 'editor-path').textContent(), 'Edit Eve · Harbor Group');
    assert.equal(await el(page, 'identity').textContent(), 'Eve');
    await el(page, 'open').click();
    assert.equal(await el(page, 'creator-description').textContent(), 'Eve · Harbor Group · Private member');
    assert.equal(await el(page, 'brief').inputValue(), '');
    assert.equal(await el(page, 'voice-name').inputValue(), 'Eve’s voice');
    // Wait beyond the fixture's known late completion interval.
    await new Promise((done) => setTimeout(done, 1500));
    assert.deepEqual(await getState(page, 'takes', 'saved', 'target'), { takes: [], saved: 'Wyatt', target: 'Eve' });
    assert.deepEqual(await page.evaluate(() => [window.voicePrototype.savedFor('member-01'), window.voicePrototype.savedFor('member-02')]), [
      { id: 'savannah', name: 'Savannah' }, { id: 'wyatt', name: 'Wyatt' },
    ]);
    await page.evaluate(() => window.voicePrototype.switchTarget('member-03', 'Mara O’Neill'));
    assert.equal(await el(page, 'voice').inputValue(), 'wyatt');
    await page.evaluate(() => window.voicePrototype.switchTarget('member-01', 'Mara O’Neill'));
    assert.equal(await el(page, 'voice').inputValue(), 'savannah');
  }, { width: 400, height: 844 });
  await run('playback error retains selection and permits retry', { case: 'playback-error' }, async (page) => {
    await el(page, 'brief').fill('Measured with a quiet warmth.');
    await generate(page);
    await el(page, 'dialogue').click();
    await status(page, 'playback-status', 'Couldn’t play');
    assert(await el(page, 'use').isDisabled());
    await play(page, 'dialogue');
    assert(await el(page, 'use').isEnabled());
    assert.deepEqual(await getState(page, 'saved'), { saved: 'Savannah' });
  });
  await run('save retry retains candidate, initial voice and user work', { case: 'save-error' }, async (page) => {
    await stage(page);
    await el(page, 'save').click();
    await status(page, 'editor-status', 'Save failed');
    assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: 'Savannah', pending: 'Mara’s voice' });
    await el(page, 'save').click();
    assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: 'Mara’s voice', pending: '' });
  });
  for (const action of ['reload-choice', 'reapply']) {
    await run('concurrent change ' + action, { case: 'stale' }, async (page) => {
      await stage(page);
      await el(page, 'save').click();
      await status(page, 'editor-status', 'saved voice changed');
      await el(page, 'save').click();
      assert.equal(await focus(page), 'reload-choice');
      assert.deepEqual(await getState(page, 'saved'), { saved: 'Wyatt' });
      await el(page, action).click();
      if (action === 'reload-choice') assert.equal(await el(page, 'voice').inputValue(), 'wyatt');
      await el(page, 'save').click();
      assert.deepEqual(await getState(page, 'saved', 'pending'), { saved: action === 'reapply' ? 'Mara’s voice' : 'Wyatt', pending: '' });
    });
  }

  for (const [surface, viewport] of [
    ['desktop', { width: 1440, height: 960 }], ['web', { width: 320, height: 540 }],
  ]) {
    await run(surface + ' duplicate display name preserves stable voice identity and prior choice', { surface }, async (page) => {
      const first = await stage(page, 'Savannah');
      assert.notEqual(first, 'savannah');
      assert.equal(await el(page, 'voice').locator('option[value=savannah]').textContent(), 'Savannah');
      assert.equal(await el(page, 'voice').locator('option:checked').textContent(), 'Savannah (new take)');
      await el(page, 'save').click();
      assert.deepEqual(await getState(page, 'savedId', 'saved'), { savedId: first, saved: 'Savannah' });
      await el(page, 'open').click();
      const second = await stage(page, 'Second custom voice');
      assert.notEqual(first, second);
      await el(page, 'voice').selectOption(first);
      await el(page, 'save').click();
      assert.deepEqual(await getState(page, 'savedId', 'saved', 'pendingId'), { savedId: first, saved: 'Savannah', pendingId: '' });
    }, viewport);
    await run(surface + ' committed gallery survives reassignment and remains available to another private member',
      { surface, editor: 'member' }, async (page) => {
        const firstVoice = await stage(page, 'Harbor denizen');
        await el(page, 'save').click();
        await el(page, 'voice').selectOption('global');
        await el(page, 'save').click();
        const generated = el(page, 'voice').locator('option[value=' + firstVoice + ']');
        assert.equal(await generated.textContent(), 'Harbor denizen');
        await page.evaluate(() => window.voicePrototype.switchTarget('member-02', 'Eve'));
        assert.equal(await generated.textContent(), 'Harbor denizen');
        assert.equal(await el(page, 'voice').inputValue(), 'wyatt');
        await el(page, 'voice').selectOption(firstVoice);
        assert.deepEqual(await getState(page, 'savedId'), { savedId: 'wyatt' });
        await el(page, 'save').click();
        assert.deepEqual(await getState(page, 'savedId'), { savedId: firstVoice });
        assert.deepEqual(await page.evaluate(() => window.voicePrototype.savedFor('member-01')), {
          id: 'global', name: 'Use the global voice',
        });
      }, viewport);
    await run(surface + ' Qwen missing, explicit availability and install', { surface, case: 'qwen-missing' }, async (page) => {
      assert(await page.getByRole('radio', { name: /MOSS/ }).isChecked());
      await page.getByRole('radio', { name: /Qwen/ }).check();
      await el(page, 'brief').fill('Quiet and measured.');
      assert(await el(page, 'generate').isDisabled());
      assert.equal(await el(page, 'install').textContent(), 'Download Qwen');
      await el(page, 'install').click();
      await generate(page);
      assert.equal((await getState(page, 'takes')).takes[0].provider, 'qwen');
      assert.deepEqual(await getState(page, 'savedId'), { savedId: 'savannah' });
    }, viewport);
    for (const action of ['cancel', 'complete']) {
      await run(surface + ' keyboard recovery when Generate becomes disabled on ' + action,
        { surface, case: 'permission' }, async (page) => {
          await el(page, 'brief').fill('Quiet and measured.');
          await el(page, 'generate').click();
          await page.getByRole('radio', { name: /MOSS/ }).check();
          await el(page, 'cancel-job').focus();
          if (action === 'cancel') {
            await page.keyboard.press('Enter');
            await status(page, 'generation-status', 'Generation cancelled');
          } else {
            await status(page, 'generation-status', 'Take ready to audition');
          }
          assert(await page.getByRole('radio', { name: /MOSS/ }).evaluate((radio) => radio === document.activeElement));
          assert.deepEqual(await getState(page, 'savedId'), { savedId: 'savannah' });
        }, viewport);
    }
    await run(surface + ' preserves focused Take 1 through late generation', { surface, case: 'late' }, async (page) => {
      await el(page, 'brief').fill('Quiet and measured.');
      await generate(page);
      await el(page, 'generate').click();
      await page.keyboard.press('Tab');
      const take = page.getByRole('radio', { name: /Take 1/ });
      assert(await take.evaluate((radio) => radio === document.activeElement));
      await status(page, 'generation-status', 'New take ready');
      assert(await take.evaluate((radio) => radio === document.activeElement));
      assert.deepEqual(await getState(page, 'savedId'), { savedId: 'savannah' });
    }, viewport);
    await run(surface + ' non-owner plays sample with renderer missing', { surface, case: 'renderer-owner' }, async (page) => {
      await el(page, 'brief').fill('Quiet and measured.');
      await generate(page);
      await play(page, 'sample');
      await status(page, 'renderer-note', 'Ask the host owner to download ZONOS3');
      assert(await el(page, 'install-renderer').isHidden());
      assert(await el(page, 'dialogue').isDisabled());
      assert(await el(page, 'use').isDisabled());
      assert.deepEqual(await getState(page, 'savedId'), { savedId: 'savannah' });
    }, viewport);
  }

  for (const [surface, viewport, theme] of [
    ['desktop', { width: 1440, height: 960 }, 'dark'],
    ['web', { width: 1440, height: 900 }, 'light'],
    ['web', { width: 400, height: 844 }, 'dark'],
  ]) {
    await run(surface + ' ' + viewport.width + ' shared host download across settings and creator', { surface, theme, case: 'install-error' }, async (page) => {
      await page.getByRole('radio', { name: /MOSS/ }).check();
      assert.deepEqual(await page.evaluate(() => Object.values(window.voicePrototype.packs).map((pack) => pack.starts || 0)), [0, 0, 0]);
      await el(page, 'cancel').click();
      await el(page, 'open-model-settings').focus();
      await page.keyboard.press('Enter');
      assert.equal(await focus(page), 'models-title');
      await el(page, 'moss-settings-download').click();
      await status(page, 'moss-settings-status', 'Downloading MOSS model');
      assert(await el(page, 'moss-settings-progress').isVisible());
      await page.screenshot({ path: join(output, surface + '-' + viewport.width + '-model-download.png') });
      await el(page, 'close-model-settings').click();
      await el(page, 'open').click();
      await status(page, 'provider-message', 'Verifying MOSS model files');
      assert(await el(page, 'provider-progress').isVisible());
      await status(page, 'provider-message', 'Download interrupted');
      assert(await el(page, 'install').isEnabled());
      await el(page, 'install').click();
      await status(page, 'provider-message', 'Downloading MOSS model');
      assert(await el(page, 'install').isHidden());
      await status(page, 'provider-message', 'MOSS model ready');
      assert.deepEqual(await page.evaluate(() => Object.values(window.voicePrototype.packs).map((pack) => pack.starts || 0)), [2, 0, 0]);
      assert.deepEqual(await getState(page, 'pending', 'savedId'), { pending: '', savedId: 'savannah' });
      await el(page, 'cancel').click();
      await el(page, 'open-model-settings').click();
      await status(page, 'moss-settings-status', 'MOSS model ready');
      assert(await el(page, 'moss-settings-download').isHidden());
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    }, viewport);
  }

  await run('renderer says Ready consistently before any take and moves focus to a useful control', { case: 'renderer-missing' }, async (page) => {
    await el(page, 'install-renderer').focus();
    await page.keyboard.press('Enter');
    await page.evaluate(() => {
      document.getElementById('install-renderer').click();
      document.getElementById('zonos-settings-download').click();
    });
    assert.equal(await page.evaluate(() => window.voicePrototype.packs.zonos.starts), 1);
    await status(page, 'renderer-note', 'Verifying ZONOS3 model files');
    await status(page, 'renderer-note', 'ZONOS3 model ready');
    assert(await page.getByRole('radio', { name: /MOSS/ }).evaluate((radio) => radio === document.activeElement));
    assert(await el(page, 'empty-takes').isVisible());
    await el(page, 'cancel').click();
    await el(page, 'open-model-settings').click();
    await status(page, 'zonos-settings-status', 'ZONOS3 model ready');
  }, { width: 400, height: 844 });

  for (const [width, height, surface, theme, editor, capture] of [
    [1440, 960, 'desktop', 'dark', 'edit', 'desktop-dark'],
    [1440, 900, 'desktop', 'light', 'create', 'desktop-light'],
    [1440, 900, 'web', 'light', 'review', 'web-wide-light'],
    [1440, 900, 'web', 'dark', 'scenario', 'web-wide-dark'],
    [400, 844, 'web', 'dark', 'member', 'web-phone-dark'],
    [400, 844, 'web', 'light', 'create', 'web-phone-light'],
    [320, 640, 'web', 'dark', 'scenario', 'web-320-dark'],
    [320, 540, 'web', 'light', 'review', 'web-320-light'],
  ]) {
    const page = await open({ surface, theme, editor }, { width, height });
    assert.equal(await page.getByRole('dialog', { name: 'Create voice' }).count(), 1);
    assert.equal(await page.getByRole('textbox', { name: 'Voice description' }).count(), 1);
    assert.equal(await el(page, 'brief').getAttribute('aria-describedby'), 'brief-hint');
    for (const id of ['generation-status', 'playback-status', 'provider-message']) {
      assert.equal(await el(page, id).getAttribute('role'), 'status');
    }
    assert.equal(await el(page, 'editor-heading').evaluate((heading) => heading.textContent.length > 0), true);
    assert.equal(await focus(page), 'creator-title');
    for (const id of ['close', 'brief', 'generate', 'cancel', 'use']) {
      assert((await el(page, id).boundingBox()).height >= 44, `${id} misses 44px at ${width}`);
    }
    if (capture === 'web-phone-dark') {
      const footer = await page.locator('.dialog-footer').boundingBox();
      assert.equal(footer.y + footer.height, height);
      await page.screenshot({ path: join(output, 'web-phone-describe.png') });
    }
    await el(page, 'brief').fill('Middle register, soft but clear, measured pace and a little dry warmth.');
    await generate(page);
    if (capture === 'web-phone-dark') {
      await play(page, 'dialogue', false);
      assert.equal(await focus(page), 'stop');
      const stop = await el(page, 'stop').boundingBox();
      assert(stop.y >= 0 && stop.y + stop.height <= height);
      await page.screenshot({ path: join(output, 'web-phone-playing.png') });
      await el(page, 'stop').click();
    } else {
      await play(page, 'dialogue');
    }
    await page.getByRole('radio', { name: /Qwen/ }).check();
    await generate(page, 'New take ready');
    assert(await el(page, 'use').isEnabled());
    if (width <= 400) await el(page, 'voice-name').scrollIntoViewIfNeeded();
    const { horizontal, bodyHorizontal, pinned, contrast, reduced } = await page.evaluate(() => {
      const scroller = document.querySelector('.dialog-scroll');
      const rect = document.querySelector('.dialog-footer').getBoundingClientRect();
      const css = getComputedStyle(document.documentElement);
      const luminance = (token) => {
        const hex = css.getPropertyValue('--' + token).trim().slice(1);
        const parts = (hex.length === 3 ? [...hex].map((ch) => ch.repeat(2)) : hex.match(/../g)).map((part) => {
          const channel = parseInt(part, 16) / 255;
          return channel <= .04045 ? channel / 12.92 : ((channel + .055) / 1.055) ** 2.4;
        });
        return parts[0] * .2126 + parts[1] * .7152 + parts[2] * .0722;
      };
      const pairs = [
        ['text', 'card', 4.5], ['text', 'field', 4.5], ['text', 'surface', 4.5], ['text', 'raised', 4.5],
        ['muted', 'surface', 4.5], ['muted', 'card', 4.5], ['muted', 'field', 4.5], ['muted', 'raised', 4.5],
        ['on', 'accent', 4.5], ['error', 'card', 4.5], ['error', 'bg', 4.5],
        ['edge', 'field', 3], ['edge', 'card', 3], ['edge', 'surface', 3], ['focus', 'card', 3], ['accent', 'raised', 3],
      ];
      return {
        horizontal: scroller.scrollWidth - scroller.clientWidth,
        bodyHorizontal: document.documentElement.scrollWidth - innerWidth,
        pinned: rect.top >= 0 && (innerWidth <= 640 ? Math.abs(rect.bottom - innerHeight) < 1 : rect.bottom <= innerHeight),
        contrast: pairs.map(([fg, bg, limit]) => {
          const [a, b] = [luminance(fg), luminance(bg)].sort((x, y) => y - x);
          return { fg, bg, limit, ratio: (a + .05) / (b + .05) };
        }),
        reduced: matchMedia('(prefers-reduced-motion: reduce)').matches,
      };
    });
    assert(horizontal <= 1 && bodyHorizontal <= 1 && pinned && reduced);
    for (const { fg, bg, limit, ratio } of contrast) assert(ratio >= limit, `${theme} ${fg}/${bg}: ${ratio.toFixed(2)} < ${limit}`);
    await page.screenshot({ path: join(output, capture + '.png') });
    await el(page, 'close').focus();
    await page.keyboard.press('Shift+Tab');
    assert.equal(await focus(page), 'use');
    await page.keyboard.press('Tab');
    assert.equal(await focus(page), 'close');
    // Browsers can place a tab stop on the scrollable panel itself.
    for (let index = 0; index < 20; index++) {
      await page.keyboard.press('Tab');
      assert(await page.evaluate(() => document.getElementById('creator').contains(document.activeElement)));
    }
    await page.keyboard.press('Escape');
    await page.locator('#creator[open]').waitFor({ state: 'hidden' });
    assert.equal(await focus(page), 'open');
    const voiceRow = await page.locator('#voice').evaluate((voice) => {
      const after = (left, right) => Boolean(left.compareDocumentPosition(right) & Node.DOCUMENT_POSITION_FOLLOWING);
      const ids = ['import', 'open', 'accent', 'strength', 'existing-preview'].map((id) => document.getElementById(id));
      return [voice, ...ids].slice(0, -1).every((item, index) => after(item, ids[index]));
    });
    assert(voiceRow);
    const rows = { 'desktop-dark': 'desktop-voice-row', 'web-wide-light': 'web-wide-voice-row', 'web-phone-dark': 'web-phone-voice-row' };
    if (rows[capture]) await page.screenshot({ path: join(output, rows[capture] + '.png'), fullPage: true });
    console.log('PASS layout and keyboard', capture, width + '×' + height,
      'min text', Math.min(...contrast.filter((pair) => pair.limit === 4.5).map((pair) => pair.ratio)).toFixed(2),
      'min controls', Math.min(...contrast.filter((pair) => pair.limit === 3).map((pair) => pair.ratio)).toFixed(2));
    await page.close();
  }
  if (browsers.length > 1) {
    const page = await open({ editor: 'member' }, { width: 400, height: 844 }, browsers[1]);
    await el(page, 'brief').fill('Quiet and measured.');
    await generate(page);
    await play(page, 'dialogue');
    await page.keyboard.press('Escape');
    await page.locator('#creator[open]').waitFor({ state: 'hidden' });
    assert.equal(await focus(page), 'open');
    console.log('PASS WebKit 400 CSS px playback, Escape and focus return');
    await page.close();
  }
  await stat(join(output, 'web-phone-dark.png'));
  console.log(executions.length + ' workflow cases, 8 Chromium layouts' + (browsers.length > 1 ? ', 1 WebKit phone exercise' : ''));
} finally {
  await Promise.all(browsers.map((item) => item.close()));
}
