// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { test, expect } from './support/fixtures';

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
