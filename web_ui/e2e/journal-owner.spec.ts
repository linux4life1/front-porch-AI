// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sidebar follows the speaker. An editor it opened must not: a group turn
// can move the sidebar while the user is typing, and Save still belongs to the
// character whose editor was open. Desktop twin: JournalPanel._plantMemory
// pins its owner (and session) before the dialog awaits.

import type { Page } from '@playwright/test';
import { expect, openRoute, openSettingsTab, SERIAL, test } from './support/fixtures';

test('group presence includes away care without a second switch', { tag: SERIAL }, async ({ page }) => {
  await openRoute(page, '/settings');
  await openSettingsTab(page, 'porch-life');
  const panel = page.getByTestId('porch-life-card');
  await expect(panel.getByRole('switch', { name: 'Group presence context', exact: true })).toBeAttached();
  await expect(panel.getByRole('switch', { name: 'Self-care while away' })).toHaveCount(0);
  const details = panel.getByRole('button', { name: /^Group presence context/ });
  if ((await details.getAttribute('aria-expanded')) !== 'true') await details.click();
  await expect(panel.getByText(/members you mark Away can rest/)).toBeVisible();
});

const isWide = () => !test.info().project.name.startsWith('phone');

/** Below 1024 the sidebar lives behind the header's sidebar button. On wide
 *  screens the aside can still be toggled off, so put it back when needed. */
async function openSidebar(page: Page) {
  if (isWide()) {
    if (!(await sidebarPanel(page).isVisible())) {
      await page.getByRole('button', { name: 'Toggle sidebar' }).click();
      await expect(sidebarPanel(page)).toBeVisible();
    }
    return;
  }
  const backdrop = page.locator('.chat-sidebar-backdrop');
  if ((await backdrop.count()) > 0 && (await backdrop.getAttribute('aria-hidden')) !== 'true') return;
  await page.getByRole('button', { name: 'Toggle sidebar' }).click();
}

/** The element that carries the sidebar sections at this width. */
const sidebarPanel = (page: Page) =>
  isWide() ? page.locator('.chat-aside') : page.locator('.chat-sidebar-drawer');

type ChatState = {
  activeSpeakerId?: string | null;
  cast?: { id: string; name: string }[];
  isGenerating?: boolean;
  isSettlingTurn?: boolean;
  messages?: unknown[];
};

const readState = async (page: Page) =>
  (await (await page.request.get('/api/chat/state')).json()) as ChatState;

/** The host is not writing or settling a turn. */
async function waitSettled(page: Page) {
  await expect
    .poll(async () => {
      const s = await readState(page);
      return !s.isGenerating && !s.isSettlingTurn;
    }, { timeout: 60_000 })
    .toBe(true);
}

/** Send a line and wait for its reply to land (the user line alone is not a
 *  finished turn). A 409 means the previous reply is still being written; ask
 *  again after it lands. */
async function sendTurn(page: Page, text: string) {
  for (let attempt = 0; attempt < 20; attempt++) {
    await waitSettled(page);
    const before = (await readState(page)).messages?.length ?? 0;
    const sent = await page.request.post('/api/chat/send', { data: { text } });
    if (sent.status() === 409) {
      await page.waitForTimeout(250);
      continue;
    }
    expect(sent.ok(), `send "${text}": ${sent.status()}`).toBe(true);
    await expect
      .poll(async () => {
        const s = await readState(page);
        return !s.isGenerating && !s.isSettlingTurn && (s.messages?.length ?? 0) >= before + 2;
      }, { timeout: 60_000 })
      .toBe(true);
    return;
  }
  throw new Error(`the host never accepted "${text}"`);
}

test('a journal editor keeps its character when the speaker changes', { tag: SERIAL }, async ({ page }) => {
  const library = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
  const cast = library.filter((card) => card.name === 'Porch Tester' || card.name === 'Second Guest');
  const made = await page.request.post('/api/groups', {
    data: {
      name: 'Journal Scope Review',
      memberIds: cast.map((card) => card.id),
      realism: { enabled: true },
      turnOrder: 'roundRobin',
    },
  });
  expect(made.ok()).toBe(true);
  const { id: groupId } = await made.json() as { id: string };
  try {
    expect((await page.request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
    await openRoute(page, '/chat');
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitSettled(page);

    const first = await readState(page);
    const opened = first.cast!.find((c) => c.id === (first.activeSpeakerId ?? first.cast![0].id))!;
    const other = first.cast!.find((c) => c.id !== opened.id)!;

    await openSidebar(page);
    const panel = sidebarPanel(page);
    const memorySection = panel.locator('.insight-section[data-id="journal_memory"] details').first();
    if (!(await memorySection.evaluate((d) => (d as HTMLDetailsElement).open))) {
      await memorySection.locator('summary').first().click();
    }
    const memory = panel.locator('details.tool-section', {
      has: page.locator(':scope > summary', { hasText: /^Memory$/ }),
    });
    if (!(await memory.evaluate((d) => (d as HTMLDetailsElement).open))) {
      await memory.locator(':scope > summary').click();
    }
    await memory.getByRole('button', { name: 'Plant a memory' }).click();

    const editor = page.locator('.modal.growth-editor');
    await expect(editor.locator('.drawer-head span')).toHaveText(`Plant a memory in ${opened.name}'s journal`);
    const text = `The key stays with ${opened.name}.`;
    await editor.locator('textarea').fill(text);

    // Round robin with two members moves the sidebar by the second turn.
    let flipped = false;
    for (let turn = 0; turn < 3 && !flipped; turn++) {
      await sendTurn(page, `Turn ${turn + 1}.`);
      flipped = (await readState(page)).activeSpeakerId !== opened.id;
    }
    expect(flipped, 'the sidebar followed the next speaker').toBe(true);
    await expect(sidebarPanel(page).locator('.state-card')).toContainText(other.name);

    // The open editor still names its owner, and Save writes there.
    await expect(editor.locator('.drawer-head span')).toHaveText(`Plant a memory in ${opened.name}'s journal`);
    await expect(editor.locator('textarea')).toHaveValue(text);
    await editor.getByRole('button', { name: 'Save' }).click();
    await expect(editor).toBeHidden();

    type Journal = { cards: { content: string }[] };
    const journal = async (id: string) =>
      (await (await page.request.get(`/api/chat/tools/journal?participant=${encodeURIComponent(id)}`)).json()) as Journal;
    await expect
      .poll(async () => (await journal(opened.id)).cards.some((c) => c.content === text))
      .toBe(true);
    expect((await journal(other.id)).cards.some((c) => c.content === text)).toBe(false);
  } finally {
    expect((await page.request.post(`/api/groups/${groupId}/delete`)).ok()).toBe(true);
  }
});
