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

test('stopping voice generation restores focus and ignores its late result', async ({ page, allowHttp }) => {
  const ready = { phase: 'ready', totalBytes: 1000, progress: null, error: null };
  let finishGeneration!: () => void;
  const generation = new Promise<void>((resolve) => { finishGeneration = resolve; });
  await page.route('**/api/voice/creator/status', (route) => route.fulfill({
    json: { supported: true, canDownload: true, renderer: ready, providers: { qwen: ready } },
  }));
  await page.route('**/api/voice/creator/generate', async (route) => {
    await generation;
    await route.fulfill({ json: { status: 'ready' } });
  });
  await page.route('**/api/voice/creator/cancel', async (route) => {
    finishGeneration();
    await route.fulfill({ json: { status: 'stopped' } });
  });
  const created = await page.request.post('/api/characters/create', { data: { name: 'Cancelled Voice Proof' } });
  expect(created.ok()).toBeTruthy();
  const { id } = await created.json() as { id: string };
  await page.goto(`/#/edit/${encodeURIComponent(id)}`);
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await dialog.getByLabel('Voice description').fill('A gentle alto with careful diction.');
  const start = dialog.getByRole('button', { name: 'Generate voice', exact: true });
  await start.click();
  const late = page.waitForResponse((response) => response.url().endsWith('/creator/generate'));
  await dialog.getByRole('button', { name: 'Stop', exact: true }).click();
  expect((await late).ok()).toBeTruthy();
  await expect(dialog.getByText('Voice creation stopped.')).toBeVisible();
  await expect(start).toBeFocused();
  await expect(dialog.getByRole('radio')).toHaveCount(0);

  allowHttp((url, status) => status === 409 && url.endsWith('/api/voice/creator/generate'));
  await page.unroute('**/api/voice/creator/generate');
  await page.route('**/api/voice/creator/generate', (route) => route.fulfill({
    status: 409, json: { error: 'The model could not produce a usable take.' },
  }));
  await start.click();
  await expect(dialog.getByRole('alert')).toHaveText('The model could not produce a usable take.');
  await expect(dialog.getByText('Generating voice…')).toHaveCount(0);
  await expect(start).toBeEnabled();
});
