// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Issue #837: readable chat copies sit beside the existing fpchat / JSONL
// lanes. The host builds the file; the drawer only downloads it. Its own
// file so the change adds a spec rather than editing journeys.spec.ts; the
// chat helpers below are the same as that file's.

import { readFile } from 'node:fs/promises';
import type { Page } from '@playwright/test';
import { expect, openRoute, test } from './support/fixtures';

/** The turn is fully over: Send is back and the desktop says it is idle. */
async function waitIdle(page: Page) {
  await expect(page.locator('.chat-input button.primary', { hasText: 'Send' })).toBeVisible({ timeout: 60_000 });
  await expect
    .poll(async () => {
      const s = (await (await page.request.get('/api/chat/state')).json()) as {
        isGenerating: boolean;
        isSettlingTurn?: boolean;
      };
      return !s.isGenerating && !s.isSettlingTurn;
    }, { timeout: 60_000 })
    .toBe(true);
}

async function openPorchChat(page: Page) {
  await openRoute(page, '/');
  await page.locator('.lib-card', { hasText: 'Porch Tester' }).locator('.lib-open').click();
  await expect(page.locator('.chat-view')).toBeVisible();
  await waitIdle(page);
}

async function openConversations(page: Page) {
  await page.locator('.chat-mgmt-btn').click();
  await page.locator('.conversations-btn').click();
}

test('chat export offers Plain Text and HTML copies with Configuration Info', async ({ page }) => {
  await openPorchChat(page);
  await openConversations(page);
  const bar = page.locator('.chat-package-bar');
  await bar.getByRole('button', { name: 'Export Chat' }).click();
  await expect(page.getByRole('heading', { name: 'Export Chat' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Transcript (JSONL)' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Full Front Porch' })).toBeVisible();

  const txtDownload = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Plain Text (.txt)' }).click();
  const txt = await txtDownload;
  expect(txt.suggestedFilename()).toMatch(/\.txt$/);
  const txtBody = await readFile((await txt.path())!, 'utf8');
  expect(txtBody).toContain('=== Configuration Info ===');
  expect(txtBody).toContain('Frontend: Front Porch AI');
  expect(txtBody).toContain('Character Card:');

  await bar.getByRole('button', { name: 'Export Chat' }).click();
  const htmlDownload = page.waitForEvent('download');
  await page.getByRole('button', { name: 'HTML (.html)' }).click();
  const html = await htmlDownload;
  expect(html.suggestedFilename()).toMatch(/\.html$/);
  const htmlBody = await readFile((await html.path())!, 'utf8');
  expect(htmlBody).toContain('<details class="config"><summary>Configuration Info</summary>');
  expect(htmlBody).toContain('prefers-color-scheme: dark');
});
