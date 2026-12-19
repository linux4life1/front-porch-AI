// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { test, expect } from './support/fixtures';

test.use({ serviceWorkers: 'block' });

test('the character voice creator returns keyboard focus without changing the card', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Voice Creator Keyboard Proof', description: 'A fictional archivist.' });
  await page.goto(`/#/edit/${encodeURIComponent(id)}`);
  const action = page.getByRole('button', { name: 'Create voice', exact: true });
  await expect(action).toBeEnabled();
  await action.focus();
  await page.keyboard.press('Enter');
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await expect(dialog).toBeVisible();
  await expect(dialog.getByRole('heading', { name: 'Create voice', exact: true })).toBeFocused();
  if (process.env.FPAI_VOICE_PROOF && !process.env.FPAI_VOICE_TEST_MODELS) {
    await expect(dialog.getByRole('button', { name: /Download Qwen.*ZONOS3.*GiB/ })).toBeVisible();
    await page.screenshot({ path: process.env.FPAI_VOICE_PROOF + '/web-setup.png' });
  }
  const cancel = dialog.getByRole('button', { name: 'Cancel', exact: true });
  const close = dialog.getByRole('button', { name: 'Close', exact: true });
  await page.keyboard.press('Shift+Tab');
  await expect(cancel).toBeFocused();
  await page.keyboard.press('Tab');
  await expect(close).toBeFocused();
  await page.keyboard.press('Shift+Tab');
  await expect(cancel).toBeFocused();
  await expect(dialog.getByRole('button', { name: 'Use this voice' })).toBeDisabled();
  await page.keyboard.press('Escape');
  await expect(dialog).toBeHidden();
  await expect(action).toBeFocused();
  const result = await page.request.get(`/api/characters/${encodeURIComponent(id)}/detail`);
  expect((await result.json() as { ttsVoice?: string | null }).ttsVoice ?? '').toBe('');
});

test('the setup recommendation waits for the installed generator on a cold host', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Checking voices', description: 'A prompt author.' });
  let checked = false;
  let installs = 0;
  await page.route('**/api/voice/creator/status', (route) => {
    const model = { totalBytes: 1_000_000, progress: null, error: null };
    return route.fulfill({ json: {
      supported: true, canDownload: true, setupErrorProvider: 'moss', setupError: 'Free at least 11 GiB for MOSS.', renderer: { ...model, phase: 'ready' },
      providers: { qwen: { ...model, phase: 'missing' }, moss: { ...model, phase: checked ? 'ready' : 'checking' } },
    } });
  });
  await page.route('**/api/voice/creator/install', (route) => {
    installs++;
    return route.fulfill({ json: {} });
  });
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await expect(dialog.getByText('Checking installed voice generators…')).toBeVisible();
  await expect(dialog.getByRole('button', { name: /Download/ })).toHaveCount(0);
  checked = true;
  await expect(dialog.getByLabel('Change generator')).toHaveValue('moss');
  await expect(dialog.getByText('Both models ready.')).toBeVisible();
  expect(installs).toBe(0);
  await dialog.getByLabel('Change generator').selectOption('qwen');
  await expect(dialog.getByRole('button', { name: /Download Qwen/ })).toBeEnabled();
  await expect(dialog.getByText(/Free at least 11 GiB/)).toHaveCount(0);
});

test('stopping a real voice generation restores focus', async ({ page, allowHttp, createVoiceCharacter }) => {
  const status = await (await page.request.get('/api/voice/creator/status')).json();
  test.skip(!status.supported || !Object.values(status.providers).some((m) => (m as { phase: string }).phase === 'ready'),
    'Requires a voice design model installed on the test host.');
  const id = await createVoiceCharacter({ name: 'Voice Cancellation', description: 'A fictional archivist.' });
  await page.goto(`/#/edit/${encodeURIComponent(id)}`);
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await dialog.getByLabel('Voice description').fill('A gentle alto with careful diction.');
  const start = dialog.getByRole('button', { name: 'Generate voice', exact: true });
  allowHttp((url, code) => code === 409 && url.endsWith('/api/voice/creator/generate'));
  const done = page.waitForResponse((response) => response.url().endsWith('/creator/generate'));
  await start.click();
  await dialog.getByRole('button', { name: 'Stop', exact: true }).click();
  await done;
  await expect(dialog.getByText('Voice creation stopped.')).toBeVisible();
  await expect(start).toBeFocused();
  await expect(dialog.getByRole('radio')).toHaveCount(0);
});

for (const resolution of ['Reapply my choice', 'Use saved voice']) {
  test('Edit preserves independent changes after ' + resolution, async ({ page, allowHttp, createVoiceCharacter }) => {
    const id = await createVoiceCharacter({ name: 'Two editors', description: 'Original', ttsVoice: 'savannah' });
    const path = '/api/characters/' + encodeURIComponent(id);
    const detail = async () => (await page.request.get(path + '/detail')).json();
    await page.goto('/#/edit/' + encodeURIComponent(id));
    await page.getByLabel('Title', { exact: true }).fill('Local title');
    await page.getByLabel('Text-to-speech voice').selectOption('');
    expect((await page.request.post(path, {
      data: { ttsVoice: 'wyatt', expectedVoice: 'savannah', description: 'Remote description' },
    })).ok()).toBeTruthy();
    allowHttp((url, code) => code === 409 && url.endsWith(path));
    const save = page.getByRole('button', { name: 'Save', exact: true });
    await save.click();
    await page.getByRole('button', { name: resolution }).click();
    await expect(save).toBeFocused();
    expect((await detail()).ttsVoice).toBe('wyatt');
    await save.click();
    await expect.poll(async () => (await detail()).title).toBe('Local title');
    const saved = await detail();
    expect(saved.description).toBe('Remote description');
    expect(saved.ttsVoice ?? '').toBe(resolution === 'Use saved voice' ? 'wyatt' : '');
  });
}

test('AI Review checks the saved accent before turning steering off', async ({ page, allowHttp, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Steering', description: 'Independent author', zonosAccent: { id: 'irish', strength: 1.5 } });
  const path = '/api/characters/' + encodeURIComponent(id);
  const detail = async () => (await page.request.get(path + '/detail')).json();
  await page.goto('/#/create-ai?greetings=' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Next: Realism' }).click();
  await page.getByRole('button', { name: 'Next: Review' }).click();
  const accent = page.getByLabel('ZONOS3 accent');
  await accent.selectOption('');
  const latest = { id: 'welsh', strength: 2 };
  expect((await page.request.post(path, { data: { zonosAccent: latest } })).ok()).toBeTruthy();
  allowHttp((url, code) => code === 409 && url.endsWith(path));
  const save = page.getByRole('button', { name: 'Save & Finish' });
  await save.click();
  await expect(page.getByText(/The saved accent changed/)).toBeVisible();
  await expect(accent).toHaveValue('welsh');
  expect((await detail()).zonosAccent).toEqual(latest);
  await accent.selectOption('');
  await save.click();
  await expect.poll(async () => (await detail()).zonosAccent ?? null).toBeNull();
});

test('Edit preserves independent voice and text if both authors changed the title', async ({ page, allowHttp, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Shared title', description: 'Author', ttsVoice: 'savannah', title: 'Before' });
  const path = '/api/characters/' + encodeURIComponent(id);
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await page.getByLabel('Title', { exact: true }).fill('Local title');
  await page.getByLabel('Text-to-speech voice').selectOption('');
  expect((await page.request.post(path, { data: { title: 'Remote title' } })).ok()).toBeTruthy();
  allowHttp((url, code) => code === 409 && url.endsWith(path));
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  const conflict = page.getByRole('dialog', { name: 'Saved title changed' });
  await expect(conflict.getByText('Saved title: Remote title')).toBeVisible();
  await expect(conflict.getByText('Your choice: Local title')).toBeVisible();
  await expect(page.getByLabel('Title', { exact: true })).toHaveValue('Local title');
  const saved = await (await page.request.get(path + '/detail')).json();
  expect(saved.title).toBe('Remote title');
  expect(saved.ttsVoice).toBe('savannah');
  await conflict.getByRole('button', { name: 'Use saved title' }).click();
  await expect(page.getByLabel('Title', { exact: true })).toHaveValue('Remote title');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect.poll(async () => (await (await page.request.get(path + '/detail')).json()).ttsVoice ?? '').toBe('');
  expect((await (await page.request.get(path + '/detail')).json()).title).toBe('Remote title');
});

for (const resolution of ['Reapply my choice', 'Use saved voice']) {
  test('Edit preserves independent tag decisions after ' + resolution, async ({ page, allowHttp, createVoiceCharacter }) => {
    const id = await createVoiceCharacter({ name: 'Lists', description: 'Tags', ttsVoice: 'savannah', tags: ['initial'] });
    const path = '/api/characters/' + encodeURIComponent(id);
    const detail = async () => (await page.request.get(path + '/detail')).json();
    await page.goto('/#/edit/' + encodeURIComponent(id));
    await page.getByPlaceholder('Add a tag...').fill('local,guest');
    await page.getByRole('button', { name: 'Add tag' }).click();
    await page.getByLabel('Text-to-speech voice').selectOption('');
    expect((await page.request.post(path, {
      data: { ttsVoice: 'wyatt', expectedVoice: 'savannah', tags: ['initial', 'remote'] },
    })).ok()).toBeTruthy();
    allowHttp((url, code) => code === 409 && url.endsWith(path));
    const save = page.getByRole('button', { name: 'Save', exact: true });
    await save.click();
    await page.getByRole('button', { name: resolution }).click();
    await save.click();
    const dialog = page.getByRole('dialog', { name: 'Saved tags changed' });
    await expect(dialog.getByRole('list').first().getByRole('listitem')).toHaveText(['initial', 'remote']);
    await expect(dialog.getByRole('list').last().getByRole('listitem')).toHaveText(['initial', 'local,guest']);
    expect((await detail()).tags).toEqual(['initial', 'remote']);
    const keepLocal = resolution === 'Reapply my choice';
    await dialog.getByRole('button', { name: keepLocal ? 'Reapply my choice' : 'Use saved tags' }).click();
    await expect(save).toBeFocused();
    expect((await detail()).tags).toEqual(['initial', 'remote']);
    await save.click();
    await expect(page.getByTestId('tags-field')).toHaveCount(0);
    expect((await detail()).tags).toEqual(['initial', keepLocal ? 'local,guest' : 'remote']);
  });
}

test('Edit preserves independent changes after undoing a voice choice', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Harbor', description: 'Original', ttsVoice: 'af_heart' });
  const path = '/api/characters/' + encodeURIComponent(id);
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await page.getByLabel('Title', { exact: true }).fill('Local title');
  const select = page.getByLabel('Text-to-speech voice');
  await select.selectOption('');
  await expect(select).toHaveValue('');
  await select.selectOption('af_heart');
  await expect(select).toHaveValue('af_heart');
  expect((await page.request.post(path, {
    data: { ttsVoice: 'wyatt', expectedVoice: 'af_heart', description: 'Remote description' },
  })).ok()).toBeTruthy();
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.getByTestId('tags-field')).toHaveCount(0);
  const saved = await (await page.request.get(path + '/detail')).json();
  expect(saved.description).toBe('Remote description');
  expect(saved.title).toBe('Local title');
  expect(saved.ttsVoice).toBe('wyatt');
});

test('a missing local reference is explained and preserved until the author replaces it', async ({ page, createVoiceCharacter }) => {
  const voice = 'zonos-ref-11111111-1111-4111-8111-111111111111';
  const id = await createVoiceCharacter({ name: 'Visiting author', description: 'An imported character.', ttsVoice: voice });
  await page.route('**/api/voice/status', async (route) => {
    const response = await route.fetch();
    await route.fulfill({ response, json: { ...await response.json(), creatorChatStatus: 'Ready for chat.' } });
  });
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await expect(page.getByText(/isn’t installed on this computer.*Savannah without the character accent/)).toBeVisible();
  await expect(page.getByText('Ready for chat.', { exact: true })).toHaveCount(0);
  const detail = await page.request.get('/api/characters/' + encodeURIComponent(id) + '/detail');
  expect((await detail.json()).ttsVoice).toBe(voice);
});

test('a real dialogue take previews with an edited accent and stays pending until Save', async ({ page, createVoiceCharacter, allowHttp, trackCreatedVoice }) => {
  test.skip(!process.env.FPAI_VOICE_TEST_MODELS, 'Uses the isolated pinned Qwen and ZONOS3 packs.');
  test.setTimeout(900_000);
  const id = await createVoiceCharacter({ name: 'Lantern in Winter (Archivist)', description: 'A keeper of stories.', ttsVoice: 'savannah' });
  const detail = async () => (await page.request.get('/api/characters/' + encodeURIComponent(id) + '/detail')).json();
  await page.goto('/#/edit/' + encodeURIComponent(id));
  const capture = async (name: string) => {
    const dest = process.env.FPAI_VOICE_PROOF;
    if (!dest) return;
    const settings = await (await page.request.get('/api/settings')).json();
    try {
      for (const mode of ['dark', 'light']) {
        const result = await page.request.post('/api/settings', { data: { themeId: 'harbor', darkMode: mode === 'dark' } });
        expect(result.ok()).toBe(true);
        await expect(page.locator('html')).toHaveAttribute('data-theme', mode);
        await page.screenshot({ path: dest + '/' + name + (mode === 'dark' ? '' : '-light') + '.png', animations: 'disabled' });
      }
    } finally {
      await page.request.post('/api/settings', { data: { themeId: settings.appearance.themeId, darkMode: settings.theme.mode === 'dark' } });
    }
  };
  const create = page.getByRole('button', { name: 'Create voice', exact: true });
  await create.scrollIntoViewIfNeeded();
  await capture('web-wide-editor');
  await create.click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  const firstPrompt = 'A calm adult woman with a warm alto, careful diction and gentle pauses.';
  await dialog.getByLabel('Voice description').fill(firstPrompt);
  await expect(dialog.getByLabel('Change generator')).toHaveValue('qwen');
  await dialog.getByRole('button', { name: 'Generate voice' }).click();
  const hear = dialog.getByRole('button', { name: 'Hear in dialogue', exact: true });
  await expect(hear).toBeEnabled({ timeout: 280_000 });
  const first = dialog.getByRole('radio', { name: /Take 1 ·/ });
  await expect(first).toBeChecked();
  await dialog.getByLabel('Voice description').fill('An upbeat adult with a bright voice and lively, clear phrasing.');
  await dialog.getByRole('button', { name: 'Generate another' }).click();
  await expect(dialog.getByRole('radio', { name: /Take 2 ·/ })).toBeChecked({ timeout: 280_000 });
  await first.check();
  // Delay the actual model result until Stop has reached the host. The
  // replacement is already committed, so only takes 1 and 3 still exist.
  let published = false;
  let release!: () => void;
  const inTransit = new Promise<void>((resolve) => { release = resolve; });
  await page.route('**/api/voice/creator/generate', async (route) => {
    const response = await route.fetch({ timeout: 280_000 });
    expect(response.ok()).toBe(true);
    published = true;
    await inTransit;
    await route.fulfill({ response });
  }, { times: 1 });
  await dialog.getByRole('button', { name: 'Replace take 2' }).click();
  try {
    await expect.poll(() => published, { timeout: 280_000 }).toBe(true);
    await dialog.getByRole('button', { name: 'Stop', exact: true }).click();
    await expect(dialog.getByText('Take 3 finished before Stop.')).toBeVisible();
    await expect(first).toBeChecked();
  } finally {
    release();
  }
  await expect(dialog.getByRole('radio', { name: /Take 3 ·/ })).toBeEnabled();
  await expect(dialog.getByText('Selected description · ' + firstPrompt)).toBeVisible();
  await expect(dialog.getByRole('radio', { name: /Take 2 ·/ })).toHaveCount(0);
  await dialog.getByRole('radio', { name: /Take 3 ·/ }).check();
  await first.check();
  await expect(dialog.getByRole('button', { name: 'Replace take 3' })).toBeEnabled();
  const use = dialog.getByRole('button', { name: 'Use this voice' });
  await expect(use).toBeDisabled();
  await expect(dialog.getByLabel('Voice name')).toHaveValue('Lantern in Winter (Archivist)');
  await dialog.getByLabel('Voice name').fill('Lantern Voice');
  await capture('web-wide-dialog');
  const wide = page.viewportSize()!;
  await page.setViewportSize({ width: 320, height: 480 });
  await expect(dialog).toBeVisible();
  expect(await dialog.evaluate((element) => element.scrollWidth <= element.clientWidth)).toBe(true);
  await hear.scrollIntoViewIfNeeded();
  await capture('web-phone-dialog');
  await page.setViewportSize(wide);
  // Simulate a slow connection delivering the original request AFTER Stop.
  const dialogue = '/api/voice/creator/dialogue';
  allowHttp((url, code) => code === 409 && url.endsWith(dialogue));
  let resume!: () => void;
  const delayed = new Promise<void>((resolve) => { resume = resolve; });
  let held = false;
  await page.route('**' + dialogue, async (route) => {
    held = true;
    await delayed;
    await route.continue();
  }, { times: 1 });
  const cancelled = page.waitForResponse((response) => response.url().endsWith(dialogue));
  try {
    await hear.click();
    await expect.poll(() => held).toBe(true);
    await dialog.getByRole('button', { name: 'Stop', exact: true }).click();
    await expect(dialog.getByText('Voice creation stopped.')).toBeVisible();
  } finally {
    resume();
  }
  expect((await cancelled).status()).toBe(409);
  expect(await (await cancelled).text()).toContain('Voice generation was interrupted.');
  await expect(use).toBeDisabled();
  await expect(first).toBeChecked();
  await hear.click();
  await expect(use).toBeEnabled({ timeout: 40_000 });
  await dialog.getByLabel('Voice name').fill('Evening\tshift');
  await expect(dialog.getByText('Remove tabs and control characters from the voice name.')).toBeVisible();
  await expect(use).toBeDisabled();
  await dialog.getByLabel('Voice name').fill('🎤'.repeat(80));
  await expect(use).toBeEnabled();
  await dialog.getByLabel('Voice name').fill('Lantern Voice');
  await use.click();
  await expect(page.getByText('Lantern Voice · Pending save')).toBeVisible();
  await page.getByRole('button', { name: 'Change voice', exact: true }).click();
  await expect(dialog.getByLabel('Voice description')).toHaveValue(firstPrompt);
  await dialog.getByRole('button', { name: 'Cancel', exact: true }).click();
  await expect(page.getByLabel('Text-to-speech voice')).toHaveCount(0);
  const settings = page.getByRole('dialog', { name: 'Voice & Media settings' });
  await page.getByRole('button', { name: 'Voice & Media settings' }).click();
  await expect(settings.getByLabel('Enable text-to-speech')).not.toBeChecked();
  await expect(settings.getByLabel('Use ZONOS3 Mini')).toBeVisible();
  await expect(settings.getByText('ZONOS3 model ready', { exact: true })).toBeVisible();
  await settings.getByRole('button', { name: 'Done' }).click();
  const accent = page.getByLabel('ZONOS3 accent');
  await accent.focus();
  await accent.selectOption('irish');
  await expect(accent).toBeFocused();
  await page.getByRole('button', { name: 'Preview this voice' }).click();
  await expect(page.locator('audio[controls]')).toBeVisible({ timeout: 40_000 });
  await capture('web-staged');
  expect((await detail()).ttsVoice).toBe('savannah');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect.poll(async () => (await detail()).ttsVoice).toMatch(/^zonos-ref-/);
  const created = (await detail()).ttsVoice;
  trackCreatedVoice(created);
  expect((await detail()).zonosAccent.id).toBe('irish');
  // A hash transition can precede React unmounting the inert saving form.
  // Reopen only once the editor has actually left, then verify the saved ID.
  await expect(page).not.toHaveURL(/#\/edit\//);
  await expect(page.getByRole('heading', { name: 'Edit Lantern in Winter (Archivist)' })).toHaveCount(0);
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await expect(page.getByLabel('Text-to-speech voice')).toHaveValue((await detail()).ttsVoice);
  await page.getByRole('button', { name: 'Manage voices' }).click();
  const manager = page.getByRole('dialog', { name: 'Manage voices' });
  await expect(manager.getByText('1 character', { exact: true })).toBeVisible();
  await expect(manager.getByRole('button', { name: 'Delete', exact: true })).toBeDisabled();
  await manager.getByRole('button', { name: 'Rename' }).click();
  await expect(manager.getByLabel('Voice name')).toBeFocused();
  await manager.getByLabel('Voice name').fill('界'.repeat(81));
  await expect(manager.getByRole('button', { name: 'Save name' })).toBeDisabled();
  await manager.getByLabel('Voice name').fill('🎤'.repeat(80));
  await expect(manager.getByRole('button', { name: 'Save name' })).toBeEnabled();
  await manager.getByLabel('Voice name').fill('Lantern revised');
  await manager.getByRole('button', { name: 'Save name' }).click();
  await expect(manager.getByRole('heading', { name: 'Lantern revised' })).toBeVisible();
  await expect(manager.getByRole('button', { name: 'Rename' })).toBeFocused();
  await capture('web-library');
  await expect(manager.getByText('Lantern in Winter (Archivist)', { exact: true })).toBeVisible();
  await manager.getByRole('button', { name: 'Done' }).click();
  const picker = page.getByLabel('Text-to-speech voice');
  await expect(picker.locator('option:checked')).toContainText('Lantern revised');
  // A second editor renames this voice while the library is open.
  await page.getByRole('button', { name: 'Manage voices' }).click();
  await expect(manager.getByRole('heading', { name: 'Lantern revised' })).toBeVisible();
  const rename = await page.request.post('/api/voice/creator/library', { data: { action: 'rename', id: created, name: 'Lantern remote' } });
  expect(rename.ok()).toBe(true);
  await manager.getByRole('button', { name: 'Refresh' }).click();
  await expect(manager.getByRole('heading', { name: 'Lantern remote' })).toBeVisible();
  await manager.getByRole('button', { name: 'Done' }).click();
  await expect(picker.locator('option:checked')).toContainText('Lantern remote');
  await expect(picker).toHaveValue(created);
  const path = '/api/characters/' + encodeURIComponent(id);
  expect((await page.request.post(path, { data: { ttsVoice: '', expectedVoice: created } })).ok()).toBeTruthy();
  await page.reload();
  await expect(picker).toHaveValue('');
  await picker.selectOption(created);
  await page.getByRole('button', { name: 'Voice & Media settings' }).click();
  const engine = settings.getByLabel('Use ZONOS3 Mini');
  const wasZonos = await engine.isChecked();
  try {
    if (!wasZonos) await engine.click();
    await expect(engine).toBeChecked();
    const choices = settings.getByLabel('Default ZONOS3 voice').locator('option');
    await expect(choices.filter({ hasText: 'Lantern remote' })).toHaveCount(1);
    await settings.getByRole('button', { name: 'Manage voices' }).click();
    await manager.getByRole('button', { name: 'Rename' }).click();
    await manager.getByLabel('Voice name').fill('Lantern in settings');
    await manager.getByRole('button', { name: 'Save name' }).click();
    await expect(choices.filter({ hasText: 'Lantern in settings' })).toHaveCount(1);
    await manager.getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(manager.getByRole('button', { name: 'Cancel' })).toBeFocused();
    await manager.getByRole('button', { name: 'Delete voice' }).click();
    await expect(manager.getByText(/0 of 64 saved/)).toBeVisible();
    await expect(manager.getByRole('button', { name: 'Done' })).toBeFocused();
    await manager.getByRole('button', { name: 'Done' }).click();
    await expect(settings).toBeVisible();
    await expect(choices.filter({ hasText: 'Lantern in settings' })).toHaveCount(0);
    await settings.getByRole('button', { name: 'Manage voices' }).click();
    await expect(manager).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(manager).toBeHidden();
    await expect(settings).toBeVisible();
  } finally {
    if (!wasZonos) await page.request.post('/api/voice/settings', { data: { useZonos: false } });
  }
  await settings.getByRole('button', { name: 'Done' }).click();
  await expect(picker.locator('option:checked')).toContainText('Unavailable local voice');
  allowHttp((url, code) => code === 409 && url.endsWith(path));
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.getByText(/selected voice is no longer on this computer/)).toBeVisible();
  expect((await detail()).ttsVoice ?? '').toBe('');
  await picker.selectOption('');

  const partner = await createVoiceCharacter({ name: 'Second archivist', description: 'A partner.' });
  const groups = async () => (await (await page.request.get('/api/groups')).json()).groups;
  const before = await groups();
  const group = await page.request.post('/api/groups', {
    data: { name: 'Stale voice group', memberIds: [id, partner], memberVoices: { [partner]: created } },
  });
  if (group.ok()) {
    const saved = await group.json();
    await page.request.post('/api/groups/' + encodeURIComponent(saved.id) + '/delete');
  }
  expect(group.status()).toBe(409);
  expect(await groups()).toEqual(before);

  const settingsUrl = '/api/voice/settings';
  const prior = await (await page.request.get('/api/voice/status')).json();
  try {
    const switched = await page.request.post(settingsUrl, { data: { useZonos: true } });
    const current = await switched.json();
    expect(current.ttsEngine).toBe('zonos3');
    const response = await page.request.post(settingsUrl, { data: { zonosGlobalVoice: created } });
    expect(response.status()).toBe(409);
    expect((await (await page.request.get('/api/voice/status')).json()).globalVoice).toBe(current.globalVoice);
  } finally {
    if (prior.ttsEngine !== 'zonos3') await page.request.post(settingsUrl, { data: { useZonos: false } });
  }
});

test('guest access leaves the saved picker usable without creation or management', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Visiting author', description: 'An editor guest.' });
  // Exercise the guest UI against the host response with the owner flag off.
  // The Dart route suite independently verifies the actual authorization.
  await page.route('**/api/voice/creator/check', async (route) => {
    const response = await route.fetch();
    await route.fulfill({ response, json: { ...await response.json(), owner: false } });
  });
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await expect(page.getByText('Only the host owner can create and manage voices.')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Create voice', exact: true })).toBeDisabled();
  await expect(page.getByRole('button', { name: 'Manage voices' })).toHaveCount(0);
  await expect(page.getByLabel('Text-to-speech voice')).toBeEnabled();
  await expect(page.getByText(/Applies when you choose/)).toHaveCount(0);
});

test('AI Review retries an unavailable saved voice list without changing the assignment', async ({ page, createVoiceCharacter, allowHttp }) => {
  const id = await createVoiceCharacter({ name: 'Voice retry', description: 'Local author', ttsVoice: 'wyatt' });
  await page.goto('/#/create-ai?greetings=' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Next: Realism' }).click();
  allowHttp((url, code) => code === 503 && url.endsWith('/api/voice/status'));
  let offline = true;
  await page.route('**/api/voice/status', (route) => offline
    ? route.fulfill({ status: 503, json: { error: 'Temporary failure' } })
    : route.continue());
  await page.getByRole('button', { name: 'Next: Review' }).click();
  const section = page.getByRole('region', { name: 'Voice', exact: true });
  const message = section.getByRole('alert').filter({ hasText: 'Could not load saved voices.' });
  await expect(message).toBeVisible();
  await expect(section.getByRole('button', { name: 'Retry', exact: true })).toHaveCount(1);
  await expect(section.getByText('Voice unavailable on this engine')).toHaveCount(0);
  offline = false;
  await message.getByRole('button', { name: 'Retry' }).click();
  await expect(section.getByLabel('Text-to-speech voice')).toHaveValue('wyatt');
  await expect(message).toHaveCount(0);
  await expect(section.getByRole('button', { name: 'Create voice', exact: true })).toBeEnabled();
  await expect(section.getByRole('button', { name: 'Manage voices', exact: true })).toBeEnabled();
  await expect(section.getByRole('alert')).toHaveCount(0);
  expect((await (await page.request.get('/api/characters/' + encodeURIComponent(id) + '/detail')).json()).ttsVoice).toBe('wyatt');
});

test('a recovered voice stays reserved until the author explicitly replaces it', async ({ page }) => {
  test.skip(!process.env.FPAI_VOICE_TEST_MODELS, 'Requires Qwen and ZONOS3.');
  test.setTimeout(400_000);
  const pending = { target: 'create', draft: 'prior', take: 'old', name: 'Older name' };
  let released = 0;
  await page.route('**/api/voice/creator/pending', (route) => route.fulfill({ json: { pending } }));
  await page.route('**/api/voice/creator/discard', (route) => {
    if (route.request().postDataJSON().draft !== pending.draft) return route.continue();
    released++;
    return route.fulfill({ json: { status: 'ok' } });
  });
  await page.goto('/#/create');
  await expect(page.getByText('Older name · Recovered voice')).toBeVisible();
  await page.getByRole('textbox', { name: /^Name/ }).first().fill('Harbor watch');
  const dest = process.env.FPAI_VOICE_PROOF;
  if (dest) {
    await page.getByText('Older name · Recovered voice').evaluate((element) => element.scrollIntoView({ block: 'center' }));
    await page.screenshot({ path: dest + '/web-create-recovered.png', animations: 'disabled' });
  }
  const open = page.getByRole('button', { name: 'Create voice', exact: true });
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await open.click();
  await dialog.getByRole('button', { name: 'Cancel' }).click();
  expect(released).toBe(0);
  await open.click();
  await dialog.getByLabel('Voice description').fill('A warm adult voice with measured pacing.');
  await dialog.getByRole('button', { name: 'Generate voice' }).click();
  const hear = dialog.getByRole('button', { name: 'Hear in dialogue' });
  await expect(hear).toBeEnabled({ timeout: 280_000 });
  await expect(dialog.getByLabel('Voice name')).toHaveValue('Harbor watch');
  await hear.click();
  await expect(dialog.getByText(/Confirm replacement above/)).toBeVisible({ timeout: 40_000 });
  const use = dialog.getByRole('button', { name: 'Use this voice' });
  await expect(use).toBeDisabled();
  expect(released).toBe(0);
  await dialog.getByRole('checkbox', { name: /Replace the recovered voice/ }).check();
  await use.click();
  await expect(page.getByText('Harbor watch · Pending save')).toBeVisible();
  expect(released).toBe(1);
  await page.getByRole('button', { name: 'Undo', exact: true }).click();
  await expect(open).toBeEnabled();
  expect(released).toBe(1);
});

test('return from setup refreshes steering and explains the last reserved slot', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Reserved', description: 'A keeper.', ttsVoice: 'wyatt' });
  let ready = false;
  await page.route('**/api/voice/status', async (route) => {
    const response = await route.fetch();
    await route.fulfill({ response, json: {
      ...await response.json(), ttsEnabled: true, ttsEngine: 'zonos3', zonosSupported: true, zonosPackPresent: true, zonosSteeringReady: ready,
    } });
  });
  const model = { phase: 'ready', totalBytes: 1000, progress: null, error: null };
  await page.route('**/api/voice/creator/status', (route) => route.fulfill({ json: {
    canDownload: true, supported: true, renderer: model, providers: { qwen: model, moss: model }, libraryFull: true, reservedSlots: 1,
  } }));
  const voices = Array.from({ length: 63 }, (_, i) => ({ id: 'v' + i, name: 'Voice ' + i, usage: '', locations: '' }));
  await page.route('**/api/voice/creator/library', (route) => route.fulfill({ json: { voices, reservedSlots: 1 } }));
  await page.goto('/#/edit/' + encodeURIComponent(id));
  const warning = page.getByText(/Accent steering is unavailable/);
  await expect(warning).toBeVisible();
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await expect(dialog.getByText(/1 reserved for pending saves/)).toBeVisible();
  await dialog.getByRole('button', { name: 'Manage voices' }).click();
  const manager = page.getByRole('dialog', { name: 'Manage voices' });
  await expect(manager.getByText(/63 of 64 saved/)).toBeVisible();
  await expect(manager.getByText(/reserved for pending saves/)).toBeVisible();
  await manager.getByRole('button', { name: 'Done' }).click();
  ready = true;
  await dialog.getByRole('button', { name: 'Cancel' }).click();
  await expect(warning).toHaveCount(0);
  await expect(page.getByLabel('Text-to-speech voice')).toHaveValue('wyatt');
});

test('freeing a slot in the creator keeps the manager open and refreshes the prompt', async ({ page, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Last slot', description: 'A keeper.' });
  const model = { phase: 'ready', totalBytes: 1000, progress: null, error: null };
  const voices = Array.from({ length: 64 }, (_, i) => ({
    id: 'fixture-' + i, name: 'Saved ' + i, rawName: 'Saved ' + i, usage: '', locations: '',
  }));
  await page.route('**/api/voice/creator/status', (route) => route.fulfill({ json: {
    canDownload: true, supported: true, renderer: model, providers: { qwen: model, moss: model }, libraryFull: voices.length === 64,
  } }));
  await page.route('**/api/voice/creator/library', (route) => {
    const request = route.request().postDataJSON();
    if (request.action === 'delete') {
      expect(request.id).toBe('fixture-0');
      voices.shift();
    }
    return route.fulfill({ json: { voices } });
  });
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice', exact: true });
  await dialog.getByLabel('Voice description').fill('A calm voice.');
  const generate = dialog.getByRole('button', { name: 'Generate voice' });
  await expect(generate).toBeDisabled();
  await dialog.getByRole('button', { name: 'Manage voices' }).click();
  const manager = page.getByRole('dialog', { name: 'Manage voices' });
  const first = manager.getByRole('region', { name: 'Saved 0', exact: true });
  await first.getByRole('button', { name: 'Delete', exact: true }).click();
  await first.getByRole('button', { name: 'Delete voice' }).click();
  await expect(manager.getByText(/63 of 64 saved/)).toBeVisible();
  await manager.getByRole('button', { name: 'Done' }).click();
  await expect(generate).toBeEnabled();
  await expect(dialog.getByLabel('Voice description')).toHaveValue('A calm voice.');
  await dialog.getByRole('button', { name: 'Cancel' }).click();
});
