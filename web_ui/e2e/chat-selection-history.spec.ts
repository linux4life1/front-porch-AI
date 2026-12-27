// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, SERIAL, test } from './support/fixtures';

// WebKit bypasses page.route once the PWA worker controls the page.
// Keep the real state request interceptable so this test can delay its reply.
test.use({ serviceWorkers: 'block' });

test('history retires the remote composer on new and open for the same character', { tag: SERIAL }, async ({ page, request, context }) => {
  const cards = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
  const solo = cards.find((c) => c.name === 'Porch Tester')!;
  expect((await request.post('/api/chat/select', { data: { characterId: solo.id } })).ok()).toBe(true);
  const original = (await (await request.get('/api/chat/state')).json()).sessionId as string;
  expect(original).toBeTruthy();
  await openRoute(page, '/chat');
  const title = page.locator('.chat-title');
  const send = page.locator('.chat-input button.primary', { hasText: 'Send' });
  await expect(title).toHaveText(solo.name);
  await expect(send).toBeVisible();

  // The character and title never change. Hold reads of the newly committed
  // session so only the selection event can take down the old controls.
  let created: string | undefined;
  const switchSession = async (before: string, data: { action: 'new' } | { sessionId: string }) => {
    let release!: () => void;
    const barrier = new Promise<void>((resolve) => { release = resolve; });
    const held = new Set<string>();
    await context.route('**/api/chat/state', async (route) => {
      const response = await route.fetch();
      const { sessionId } = await response.json();
      if (sessionId !== before) {
        held.add(sessionId);
        await barrier;
      }
      await route.fulfill({ response });
    });
    try {
      const response = await request.post('/api/chat/session', { data });
      expect(response.ok()).toBe(true);
      const { sessionId } = await response.json() as { sessionId: string };
      expect(sessionId).toBeTruthy();
      expect(sessionId).not.toBe(before);
      if ('action' in data) created = sessionId;
      await expect.poll(() => held.has(sessionId)).toBe(true);
      await expect(send).toBeHidden();
      await expect(title).toBeHidden();
      return sessionId;
    } finally {
      release();
      await context.unrouteAll({ behavior: 'wait' });
    }
  };

  try {
    const next = await switchSession(original, { action: 'new' });
    await expect(title).toHaveText(solo.name);
    await expect(send).toBeVisible();
    expect(await switchSession(next, { sessionId: original })).toBe(original);
    await expect(title).toHaveText(solo.name);
    await expect(send).toBeVisible();
  } finally {
    if (created) await request.post('/api/chat/session', { data: { action: 'delete', sessionId: created } });
  }
});
