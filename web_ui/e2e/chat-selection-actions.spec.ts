// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, SERIAL, test } from './support/fixtures';

// Two-client regression test for pending message actions across remote chat switches
// and server-side rejection of stale sessionId writes.
test('a remote switch clears pending delete, edit, and fork overlays and rejects stale writes', { tag: SERIAL }, async ({ page, request }) => {
  const chars = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
  const first = chars.find((c) => c.name === 'Porch Tester') ?? chars[0];
  const second = chars.find((c) => c.id !== first?.id);
  expect(first && second).toBeTruthy();

  try {
    expect((await request.post('/api/chat/select', { data: { characterId: first.id } })).ok()).toBe(true);
    const firstState = await (await request.get('/api/chat/state')).json() as {
      sessionId: string;
      messages: { index: number; text: string }[];
    };
    expect(firstState.sessionId).toBeTruthy();
    expect(firstState.messages.length).toBeGreaterThan(0);

    await openRoute(page, '/chat');
    const title = page.locator('.chat-title');
    await expect(title).toHaveText(first.name);

    // 1. Open Delete Message confirmation on chat A, then remotely switch to chat B.
    await page.getByRole('button', { name: 'Delete', exact: true }).first().click();
    const deleteDialog = page.locator('.modal', { hasText: 'Delete Message' });
    await expect(deleteDialog).toBeVisible();

    expect((await request.post('/api/chat/select', { data: { characterId: second!.id } })).ok()).toBe(true);
    await expect(title).toHaveText(second!.name);
    await expect(deleteDialog).toHaveCount(0);

    // 2. Open Edit modal on chat B, then remotely switch back to chat A.
    await page.getByRole('button', { name: 'Edit', exact: true }).first().click();
    const editDialog = page.getByRole('dialog', { name: 'Edit message' });
    await expect(editDialog).toBeVisible();

    expect((await request.post('/api/chat/select', { data: { characterId: first.id } })).ok()).toBe(true);
    await expect(title).toHaveText(first.name);
    await expect(editDialog).toHaveCount(0);

    // 3. Open Fork confirmation on chat A, then remotely switch to chat B.
    await page.getByRole('button', { name: 'Fork from here', exact: true }).first().click();
    const forkDialog = page.locator('.modal', { hasText: 'Fork Conversation' });
    await expect(forkDialog).toBeVisible();

    expect((await request.post('/api/chat/select', { data: { characterId: second!.id } })).ok()).toBe(true);
    await expect(title).toHaveText(second!.name);
    await expect(forkDialog).toHaveCount(0);

    // 4. Stale sessionId writes targeting chat A must be rejected with 409 while chat B is active.
    const secondStateBefore = await (await request.get('/api/chat/state')).json() as {
      sessionId: string;
      messages: { index: number; text: string }[];
    };
    expect(secondStateBefore.sessionId).not.toBe(firstState.sessionId);

    const staleDelete = await request.post('/api/chat/delete', {
      data: { index: 0, sessionId: firstState.sessionId },
    });
    expect(staleDelete.status()).toBe(409);

    const staleEdit = await request.post('/api/chat/edit', {
      data: { index: 0, text: 'Stale edit', sessionId: firstState.sessionId },
    });
    expect(staleEdit.status()).toBe(409);

    const staleFork = await request.post('/api/chat/fork', {
      data: { index: 0, sessionId: firstState.sessionId },
    });
    expect(staleFork.status()).toBe(409);

    const secondStateAfter = await (await request.get('/api/chat/state')).json() as {
      sessionId: string;
      messages: { index: number; text: string }[];
    };
    expect(secondStateAfter.sessionId).toBe(secondStateBefore.sessionId);
    expect(secondStateAfter.messages).toEqual(secondStateBefore.messages);
  } finally {
    await request.post('/api/chat/select', { data: { characterId: first.id } });
  }
});
