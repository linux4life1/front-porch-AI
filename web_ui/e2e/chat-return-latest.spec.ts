// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, SERIAL, test } from './support/fixtures';

// Import a real JSONL chat into the sandboxed host rather than mocking the
// transcript or find API. Both browser projects exercise the same journey.
for (const groupMode of [false, true]) {
test('searching old ' + (groupMode ? 'group' : '1:1') + ' history preserves a path to the newest message', { tag: SERIAL }, async ({ page, request }, testInfo) => {
  const name = 'Transcript Navigator ' + (groupMode ? 'Group ' : '') + testInfo.project.name;
  const before = await (await request.get('/api/chat/state')).json() as { sessionId?: string; character?: {id: string}; groupId?: string };
  const theme = await (await request.get('/api/settings')).json() as { appearance: { themeId: string }; theme: { mode: string } };
  const created = await request.post('/api/characters/create', { data: { name, description: 'Synthetic long conversation fixture.', firstMessage: 'The harbor opens.' } });
  expect(created.ok()).toBe(true);
  const { id } = await created.json() as { id: string };
  let groupId: string | undefined;
  try {
    if (groupMode) {
      const cards = (await (await request.get('/api/characters')).json()) as { name: string; id: string }[];
      const guest = cards.find(c => c.name === 'Second Guest');
      expect(guest).toBeTruthy();
      const group = await request.post('/api/groups', { data: { name: 'Synthetic Harbor Crew', memberIds: [id, guest!.id] } });
      expect(group.ok()).toBe(true);
      groupId = ((await group.json()) as { id: string }).id;
      expect((await request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
    } else {
      expect((await request.post('/api/chat/select', { data: { characterId: id } })).ok()).toBe(true);
    }
    const count = groupMode ? 200 : 1000;
    const source = [
      JSON.stringify({ user_name: 'User', character_name: name, create_date: 1_700_000_000_000 }),
      ...Array.from({length: count}, (_, index) => JSON.stringify({
        name: index % 2 ? name : 'User', is_user: index % 2 === 0,
        mes: index === 0 ? 'The old lighthouse has a cobalt key.' :
          index === count - 1 ? 'The current scene is at the harbor tonight.' :
          'Scene ' + (index + 1) + ': The boat glides beside the foggy coast.',
      })),
    ].join('\n') + '\n';
    const imported = await request.post('/api/chat/import?mismatch=dialogue', {
      data: Buffer.from(source), headers: { 'Content-Type': 'application/octet-stream' },
    });
    expect(imported.ok(), await imported.text()).toBe(true);

    for (const darkMode of [true, false]) {
      expect((await request.post('/api/settings', { data: { themeId: 'evergreen', darkMode } })).ok()).toBe(true);
      await openRoute(page, '/chat');
      const transcript = page.locator('.chat-messages');
      const jump = page.getByRole('button', { name: 'Jump to latest', exact: true });
      const current = transcript.locator('[data-msg-index="' + (count - 1) + '"]');
      await expect(current).toBeVisible();
      await expect(jump).toBeHidden();
      await page.keyboard.press('Control+f');
      const find = page.locator('.find-input');
      await expect(find).toBeVisible();
      await find.fill('cobalt key');
      await expect(page.locator('.find-count')).toHaveText('1 / 1');
      await expect(transcript.locator('[data-msg-index="0"]')).toBeVisible();
      await expect(current).toHaveCount(0);
      await expect(jump).toBeVisible();
      await find.press('Escape');
      await expect(find).toBeHidden();
      // The reader has navigated far outside the tip. Reaching the bottom
      // of those mounted rows must not masquerade as the end of the chat.
      const bounds = await transcript.boundingBox();
      expect(bounds).not.toBeNull();
      await transcript.evaluate(el => el.dispatchEvent(new PointerEvent('pointerdown', { bubbles:true })));
      await transcript.evaluate(el => { el.scrollTop = el.scrollHeight; });
      await expect.poll(async () => transcript.locator('[data-msg-index]').count()).toBeGreaterThan(12);
      await expect(jump).toBeVisible();
      await expect(current).toHaveCount(0);
      // Actual production screenshots use the app's theme tokens.
      await testInfo.attach('jump-to-latest-' + (darkMode ? 'dark' : 'light'), {
        body: await page.screenshot({ animations: 'disabled', caret: 'hide' }), contentType: 'image/png',
      });
      let historyReads = 0;
      const observe = (r: import('@playwright/test').Request) => {
        if (r.url().includes('/api/chat/history-older')) historyReads++;
      };
      page.on('request', observe);
      await jump.click();
      await expect(current).toBeInViewport();
      await expect(jump).toBeHidden();
      expect(historyReads).toBe(0);
      page.off('request', observe);
      await expect(transcript.locator('[data-msg-index]')).toHaveCount(24);
      await testInfo.attach('at-latest-' + (darkMode ? 'dark' : 'light'), {
        body: await page.screenshot({ animations: 'disabled', caret: 'hide' }), contentType: 'image/png',
      });
    }
  } finally {
    await request.post('/api/settings', { data: { themeId: theme.appearance.themeId, darkMode: theme.theme.mode === 'dark' } });
    if (before.groupId) await request.post('/api/chat/select-group', { data: { groupId: before.groupId } });
    else if (before.character?.id) await request.post('/api/chat/select', { data: { characterId: before.character.id } });
    if (before.sessionId) await request.post('/api/chat/session', { data: { sessionId: before.sessionId } });
    if (groupId) await request.post('/api/groups/' + groupId + '/delete');
    await request.post('/api/characters/' + id + '/delete');
  }
});
}
