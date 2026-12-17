// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// First-release field expander against the real app. The World description is
// the new plain-prose workflow: its full-page editor discards on Cancel/Escape,
// Apply returns the draft to the World form without saving, and only the form's
// Save Changes persists it.

import { expect, openRoute, SERIAL, test } from './support/fixtures';

type WorldRow = { name: string; description?: string };

const NAME = 'Field Expander World';

test(
  'field expander: World description Cancel/Apply returns to the form and Save persists',
  { tag: SERIAL },
  async ({ page }) => {
    const list = async () =>
      ((await (await page.request.get('/api/worlds')).json()) as { worlds: WorldRow[] }).worlds;
    const cleanup = async () => {
      for (const w of await list()) {
        if (w.name === NAME) {
          await page.request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
        }
      }
    };
    const description = async () => (await list()).find((w) => w.name === NAME)?.description;
    await cleanup();
    try {
      const created = await page.request.post('/api/worlds', {
        data: { name: NAME, description: 'Original prose.', climateEnabled: false, create: true },
      });
      expect(created.ok()).toBe(true);

      await openRoute(page, '/worlds');
      const card = page.locator('.wsg-world-card').filter({ hasText: NAME });
      await expect(card).toHaveCount(1);
      await card.getByTitle('Edit').click();

      const worldEditor = page.locator('.world-edit');
      await expect(worldEditor).toHaveCount(1);
      const trigger = worldEditor.getByRole('button', { name: 'Expand Description (place prose)' });
      const inline = worldEditor.getByRole('textbox', { name: 'Description (place prose)' });
      const dialog = page.getByRole('dialog', { name: 'Description (place prose)' });
      const expanded = dialog.getByRole('textbox', { name: 'Description (place prose)' });

      await trigger.click();
      await expect(dialog).toBeVisible();
      await expanded.fill('Discarded draft.\n\nShould not reach the form.');
      await dialog.getByRole('button', { name: 'Cancel' }).click();
      await expect(dialog).toHaveCount(0);
      await expect(inline).toHaveValue('Original prose.');

      await trigger.click();
      await expect(dialog).toBeVisible();
      await expanded.fill('Escaped draft.\n\nShould not reach the form either.');
      await page.keyboard.press('Escape');
      await expect(dialog).toHaveCount(0);
      await expect(inline).toHaveValue('Original prose.');

      await trigger.click();
      await expect(dialog).toBeVisible();
      await expanded.fill('First paragraph.\n\nSecond paragraph.');
      await dialog.getByRole('button', { name: 'Apply' }).click();
      await expect(dialog).toHaveCount(0);
      await expect(inline).toHaveValue('First paragraph.\n\nSecond paragraph.');
      // Apply only returned the draft to the form. Nothing is persisted yet.
      expect(await description()).toBe('Original prose.');

      await worldEditor.getByRole('button', { name: 'Save Changes', exact: true }).click();
      await expect(worldEditor).toHaveCount(0);
      await expect.poll(description, { message: 'Save Changes persists the applied prose' }).toBe(
        'First paragraph.\n\nSecond paragraph.',
      );

      await card.getByTitle('Edit').click();
      await expect(worldEditor).toHaveCount(1);
      await expect(inline).toHaveValue('First paragraph.\n\nSecond paragraph.');
      await trigger.click();
      await expect(expanded).toHaveValue('First paragraph.\n\nSecond paragraph.');
      await dialog.getByRole('button', { name: 'Cancel' }).click();
      await expect(dialog).toHaveCount(0);
    } finally {
      await cleanup();
    }
  },
);
