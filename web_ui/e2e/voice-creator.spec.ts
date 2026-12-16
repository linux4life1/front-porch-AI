// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { test, expect } from './support/fixtures';

test.use({ serviceWorkers: 'block' });

test('the character voice creator returns keyboard focus without changing the card', async ({ page }) => {
  const created = await page.request.post('/api/characters/create', {
    data: { name: 'Voice Creator Keyboard Proof', description: 'A fictional archivist.' },
  });
  expect(created.ok()).toBeTruthy();
  const { id } = await created.json() as { id: string };
  await page.goto(`/#/edit/${encodeURIComponent(id)}`);
  const action = page.getByRole('button', { name: 'Create voice', exact: true });
  await action.focus();
  await page.keyboard.press('Enter');
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await expect(dialog).toBeVisible();
  await expect(dialog.getByRole('heading', { name: 'Create voice', exact: true })).toBeFocused();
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

test('stopping a real voice generation restores focus', async ({ page, allowHttp }) => {
  const status = await (await page.request.get('/api/voice/creator/status')).json();
  test.skip(!status.supported || !Object.values(status.providers).some((m) => (m as { phase: string }).phase === 'ready'),
    'Requires a voice design model installed on the test host.');
  const created = await page.request.post('/api/characters/create', {
    data: { name: 'Voice Cancellation', description: 'A fictional archivist.' },
  });
  const { id } = await created.json();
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
  test('Edit preserves independent changes after ' + resolution, async ({ page, allowHttp }) => {
    const created = await page.request.post('/api/characters/create', {
      data: { name: 'Two editors', description: 'Original', ttsVoice: 'savannah' },
    });
    const { id } = await created.json();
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

test('AI Review checks the saved accent before turning steering off', async ({ page, allowHttp }) => {
  const created = await page.request.post('/api/characters/create', {
    data: { name: 'Steering', description: 'Independent author', zonosAccent: { id: 'irish', strength: 1.5 } },
  });
  const { id } = await created.json();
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

test('Edit preserves independent voice and text if both authors changed the title', async ({ page, allowHttp }) => {
  const created = await page.request.post('/api/characters/create', {
    data: { name: 'Shared title', description: 'Author', ttsVoice: 'savannah', title: 'Before' },
  });
  const { id } = await created.json();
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
  test('Edit preserves independent tag decisions after ' + resolution, async ({ page, allowHttp }) => {
    const created = await page.request.post('/api/characters/create', {
      data: { name: 'Lists', description: 'Tags', ttsVoice: 'savannah', tags: ['initial'] },
    });
    const { id } = await created.json();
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

test('Edit preserves independent changes after undoing a voice choice', async ({ page }) => {
  const created = await page.request.post('/api/characters/create', {
    data: { name: 'Harbor', description: 'Original', ttsVoice: 'savannah' },
  });
  const { id } = await created.json();
  const path = '/api/characters/' + encodeURIComponent(id);
  await page.goto('/#/edit/' + encodeURIComponent(id));
  await page.getByLabel('Title', { exact: true }).fill('Local title');
  const select = page.getByLabel('Text-to-speech voice');
  await select.selectOption('');
  await expect(select).toHaveValue('');
  await select.selectOption('savannah');
  await expect(select).toHaveValue('savannah');
  expect((await page.request.post(path, {
    data: { ttsVoice: 'wyatt', expectedVoice: 'savannah', description: 'Remote description' },
  })).ok()).toBeTruthy();
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.getByTestId('tags-field')).toHaveCount(0);
  const saved = await (await page.request.get(path + '/detail')).json();
  expect(saved.description).toBe('Remote description');
  expect(saved.title).toBe('Local title');
  expect(saved.ttsVoice).toBe('wyatt');
});
