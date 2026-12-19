// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import type { Request } from '@playwright/test';
import { expect, openRoute, SERIAL, test } from './support/fixtures';

// WebKit bypasses page.route once the PWA worker controls the page.
// Keep the real state request interceptable so this test can delay its reply.
test.use({ serviceWorkers: 'block' });

test('a remote selection retires the previous chat before the new state arrives', { tag: SERIAL }, async ({ page, request, context }) => {
  const cards = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
  const solo = cards.find((c) => c.name === 'Porch Tester')!;
  const guest = cards.find((c) => c.name === 'Second Guest')!;
  const select = async (characterId: string) => {
    expect((await request.post('/api/chat/select', { data: { characterId } })).ok()).toBe(true);
  };
  await select(solo.id);
  await openRoute(page, '/chat');
  const title = page.locator('.chat-title');
  const send = page.locator('.chat-input button.primary', { hasText: 'Send' });
  await expect(title).toHaveText(solo.name);
  await expect(send).toBeVisible();

  const group = await request.post('/api/groups', {
    data: { name: 'Selection test', memberIds: [solo.id, guest.id] },
  });
  expect(group.ok()).toBe(true);
  const { id: groupId } = await group.json() as { id: string };
  // Hold the real response from the shared host while another client switches
  // chats. No navigation in this tab, so the socket must retire the old view.
  let release!: () => void;
  const barrier = new Promise<void>((resolve) => { release = resolve; });
  const held: Request[] = [];
  // A library refresh can overlap the selection read. Let every handler
  // finish before dropping interception, including on a failed assertion.
  const releaseReads = async () => {
    release();
    await context.unrouteAll({ behavior: 'wait' });
  };
  try {
    await context.route('**/api/chat/state', async (route) => {
      const response = await route.fetch();
      if ((await response.json()).groupId === groupId) {
        held.push(route.request());
        await barrier;
      }
      await route.fulfill({ response });
    });
    expect((await request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
    await expect.poll(() => held.length).toBeGreaterThan(0);
    await expect(send).toBeHidden();
    await expect(title).toBeHidden();

    // Choose again before the group read completes. Its late response must
    // never restore the superseded group over the new selection.
    await select(guest.id);
    await expect(title).toHaveText(guest.name);
    await expect(send).toBeVisible();
    await releaseReads();
    for (const read of held) {
      const reply = await read.response();
      expect(reply?.ok()).toBe(true);
      await reply!.finished();
    }
    // Let the browser paint any stale state before checking the selection.
    await page.evaluate(() => new Promise<void>((resolve) =>
      requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
    ));
    await expect(title).toHaveText(guest.name);
    await expect(send).toBeVisible();
  } finally {
    await releaseReads();
    await select(solo.id);
    await request.post(`/api/groups/${groupId}/delete`);
  }
});
