// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What people actually do on the phone, end to end against the real app:
// sign in, open a character, chat, then edit / regenerate / swipe /
// continue / delete, switch conversations, and change a setting that must
// survive a reload. Replies come from the host's stand-in backend; the text
// is FPAI_REPLY.

import { readFile } from 'node:fs/promises';
import type { APIRequestContext, Locator, Page } from '@playwright/test';
import { sendLine } from './support/composer';
import { expect, openRoute, openSettingsTab, SERIAL, test } from './support/fixtures';

const REPLY = process.env.FPAI_REPLY ?? '';

test('expression workspace keeps its own prompt and picture across tabs', async ({ page, allowHttp }) => {
  const original = await (await page.request.get('/api/image/config')).json() as {
    backend: string; localUrl: string;
  };
  // No image backend runs in this sandbox. Exercise preparation against the
  // real app; generation and import remain covered by the Flutter pack journey.
  allowHttp((url, status) => status === 404 && /\/api\/image\/expression-pack\/source/.test(url));
  try {
    const configured = await page.request.post('/api/image/config', {
      data: { backend: 'a1111', localUrl: 'http://127.0.0.1:9', currentPassword: process.env.FPAI_PASSWORD },
    });
    expect(configured.ok()).toBe(true);
    await openRoute(page, '/images');
    const panel = page.locator('#studio-pack-panel');
    await page.getByRole('tab', { name: 'Expression pack', exact: true }).click();
    await panel.getByLabel('Character', { exact: true }).selectOption({ label: 'Porch Tester' });
    await panel.getByLabel('Image prompt', { exact: true }).fill('A deliberate pack portrait');
    await panel.getByLabel('Pack picture file').setInputFiles({
      name: 'pack-source.png', mimeType: 'image/png',
      buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAEAAAABQCAIAAAAm3eQSAAAAkUlEQVR4nO3PUQkAIBTAQGOb5CUxoCH8OITBAtzWnvN1iwsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKCB8YiXgQvuWSoOwHWgQgAAAABJRU5ErkJggg==', 'base64'),
    });
    await expect(panel).toContainText('Source: pack-source.png');
    await expect(panel.getByRole('button', { name: 'Start pack', exact: true })).toBeEnabled();
    await page.getByRole('tab', { name: 'Create', exact: true }).click();
    await expect(panel).toBeHidden();
    await page.getByRole('tab', { name: 'Edit', exact: true }).click();
    await page.getByRole('tab', { name: 'Expression pack', exact: true }).click();
    await expect(panel.getByLabel('Image prompt', { exact: true })).toHaveValue('A deliberate pack portrait');
    await expect(panel).toContainText('Source: pack-source.png');
    await panel.getByRole('button', { name: 'Use character portrait', exact: true }).click();
    await expect(panel).not.toContainText('Source: pack-source.png');
    await expect(panel.getByLabel('Image prompt', { exact: true })).toHaveValue('A deliberate pack portrait');
  } finally {
    const restored = await page.request.post('/api/image/config', {
      data: { backend: original.backend, localUrl: original.localUrl, currentPassword: process.env.FPAI_PASSWORD },
    });
    expect(restored.ok()).toBe(true);
  }
});

test('the Remote API stove offers each host and asks a keyless one for its key', async ({ page }) => {
  const original = await (await page.request.get('/api/image/config')).json() as {
    backend: string; imageRemoteHost?: string;
  };
  try {
    const configured = await page.request.post('/api/image/config', {
      data: { backend: 'remote', imageRemoteHost: 'openrouter', currentPassword: process.env.FPAI_PASSWORD },
    });
    expect(configured.ok()).toBe(true);
    await openRoute(page, '/images');
    const stove = page.locator('.fp-remote');
    await expect(stove).toContainText('Remote API');
    const hosts = stove.getByRole('radiogroup', { name: 'Remote host' });
    await expect(hosts.getByRole('radio')).toHaveCount(3);
    await expect(hosts.getByRole('radio', { name: /OpenRouter/ })).toHaveAttribute('aria-checked', 'true');
    await expect(stove).toContainText('Paste your OpenRouter key to use it here');
    await expect(stove).toContainText('Add an OpenRouter key, or pick another host.');
    await expect(stove.getByRole('button', { name: 'Generate', exact: true })).toBeDisabled();
    await expect(page.getByText('LoRA', { exact: true })).toHaveCount(0);
    await hosts.getByRole('radio', { name: /xAI/ }).click();
    await expect(hosts.getByRole('radio', { name: /xAI/ })).toHaveAttribute('aria-checked', 'true');
    await expect(stove).toContainText('https://api.x.ai/v1');
  } finally {
    const restored = await page.request.post('/api/image/config', {
      data: {
        backend: original.backend,
        ...(original.imageRemoteHost ? { imageRemoteHost: original.imageRemoteHost } : {}),
        currentPassword: process.env.FPAI_PASSWORD,
      },
    });
    expect(restored.ok()).toBe(true);
  }
});

const rows = (page: Page) => page.locator('.chat-messages .msg-row');
const lastRow = (page: Page) => rows(page).last();
const action = (row: Locator, title: string) => row.locator(`.msg-actions button[title="${title}"]`);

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

async function send(page: Page, text: string) {
  await sendLine(page, text);
  await expect(rows(page).filter({ hasText: text })).toHaveCount(1);
  await waitIdle(page);
  await expect(lastRow(page).locator('.bubble.ai')).toContainText(REPLY);
}

/** The sidebar is the wide column at ≥1024 and a drawer below (PR 1b). */
const isWide = () => !test.info().project.name.startsWith('phone');

/** Below 1024 the sidebar lives behind the header's sidebar button. */
async function openSidebar(page: Page) {
  if (isWide()) return;
  const backdrop = page.locator('.chat-sidebar-backdrop');
  if ((await backdrop.count()) > 0 && (await backdrop.getAttribute('aria-hidden')) !== 'true') {
    return;
  }
  await page.getByRole('button', { name: 'Toggle sidebar' }).click();
}

/** The element that carries the sidebar sections at this width. */
function sidebarPanel(page: Page) {
  return isWide() ? page.locator('.chat-aside') : page.locator('.chat-sidebar-drawer');
}

/** Below 1024 the drawer covers the chat; close it before tapping the chat. */
async function closeSidebar(page: Page) {
  if (isWide()) return;
  const close = page.locator('.chat-sidebar-drawer').getByRole('button', { name: 'Close' });
  if (await close.isVisible()) await close.click();
}

/** The Director card is always open, as on the desktop (PR 5), and only
 *  mounts once a guest has joined. */
async function openDirectorCard(page: Page) {
  await openSidebar(page);
  const card = sidebarPanel(page).locator('.director-card').first();
  await expect(card).toBeVisible();
  await expect(card.locator('.director-strip')).toBeVisible();
}

async function openConversations(page: Page) {
  await page.locator('.chat-mgmt-btn').click();
  await page.locator('.conversations-btn').click();
}

async function openChatSettings(page: Page) {
  await openSidebar(page);
  await page.locator('.sidebar-main-settings').click();
  await page.getByRole('menuitem', { name: /Chat Settings/ }).click();
}

async function openModelSheet(page: Page) {
  await openSidebar(page);
  await page.locator('.sidebar-main-settings').click();
  await page.getByRole('menuitem', { name: /Model Settings/ }).click();
}

test.describe('signing in', () => {
  test.use({ storageState: { cookies: [], origins: [] } });

  test('a wrong password says so; the right one opens the library', async ({ page, allowHttp }) => {
    allowHttp((url, status) => status === 401 && /\/api\/(auth\/login|auth\/state|chat\/state)/.test(url));
    await page.goto('/');
    await page.getByLabel('Username').fill(process.env.FPAI_USER!);
    await page.getByLabel('Password').fill('not-the-password');
    await page.getByRole('button', { name: 'Sign in' }).click();
    await expect(page.locator('.auth-card .error')).toBeVisible();

    await page.getByLabel('Password').fill(process.env.FPAI_PASSWORD!);
    await page.getByRole('button', { name: 'Sign in' }).click();
    await expect(page.locator('.lib-card', { hasText: 'Porch Tester' })).toBeVisible();
  });
});

test.describe.serial('a conversation', { tag: SERIAL }, () => {
  test('open a character, start a fresh chat, and get a reply', async ({ page }) => {
    await openPorchChat(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    await expect(rows(page)).toHaveCount(1); // just the greeting
    await send(page, 'The swing creaks as I sit down.');
  });

  test('edit a message and save it (#330)', async ({ page }) => {
    await openPorchChat(page);
    const phone = test.info().project.name.startsWith('phone');
    if (phone) {
      // env(safe-area-inset-*) is 0 in this browser. The sheet reads these
      // custom properties first, so the notch padding is real for the hit test.
      await page.addStyleTag({
        content:
          'html{--fp-safe-top:59px;--fp-safe-right:0px;--fp-safe-bottom:34px;--fp-safe-left:0px}',
      });
    }
    const mine = rows(page).filter({ hasText: 'The swing creaks as I sit down.' });
    await action(mine, 'Edit').click();
    const editor = page.getByRole('dialog', { name: 'Edit message' });
    await expect(editor).toBeVisible();
    if (phone) {
      const cancel = editor.getByRole('button', { name: 'Cancel' });
      const box = await cancel.boundingBox();
      const vp = page.viewportSize();
      if (!box || !vp) throw new Error('Edit sheet Cancel is not in the layout');
      expect(box.y).toBeGreaterThanOrEqual(0);
      expect(box.y + box.height).toBeLessThanOrEqual(vp.height);
      const hit = await page.evaluate(({ x, y }) => {
        const el = document.elementFromPoint(x, y);
        return el?.closest('button')?.textContent?.trim() ?? '';
      }, { x: box.x + box.width / 2, y: box.y + box.height / 2 });
      expect(hit).toBe('Cancel');
    }
    await editor.locator('textarea.msg-edit-body').fill('I sit on the porch swing instead.');
    await editor.getByRole('button', { name: 'Save' }).click();
    await expect(editor).toBeHidden();
    await expect(rows(page).filter({ hasText: 'I sit on the porch swing instead.' })).toHaveCount(1);

    // Cancel leaves the message alone.
    await action(rows(page).filter({ hasText: 'porch swing instead' }), 'Edit').click();
    await expect(editor).toBeVisible();
    await editor.getByRole('button', { name: 'Cancel' }).click();
    await expect(editor).toBeHidden();
  });

  test('find a word in the chat with Ctrl+F, step through it, and close', async ({ page }) => {
    await openPorchChat(page);
    await page.keyboard.press('ControlOrMeta+f');
    const bar = page.locator('.find-bar');
    await expect(bar).toBeVisible();
    await bar.locator('input.find-input').fill('porch swing');
    await expect(bar.locator('.find-count')).toHaveText(/^1 \/ \d+$/);
    const lit = page.locator('mark.find-hit.active');
    await expect(lit).toHaveCount(1);
    await expect(lit).toHaveText(/porch swing/i);

    // A word that is nowhere says so instead of counting.
    await bar.locator('input.find-input').fill('zzqx-not-here');
    await expect(bar.locator('.find-count')).toHaveText('No matches');
    await expect(page.locator('mark.find-hit')).toHaveCount(0);

    // Every counted hit lights something. A 1:1 chat draws no speaker
    // label, so the character's name only counts where it is in the text
    // ("porch" alone hits the text and the name Porch Tester).
    const scanned = page.waitForResponse((r) => r.url().includes('/api/chat/search?q=Porch'));
    await bar.locator('input.find-input').fill('Porch');
    await scanned;
    const count = bar.locator('.find-count');
    await expect(count).toHaveText(/^1 \/ \d+$/);
    const total = Number(/\/ (\d+)$/.exec((await count.textContent()) ?? '')?.[1]);
    await expect(page.locator('mark.find-hit')).toHaveCount(total);

    await bar.locator('input.find-input').fill('porch swing');
    await expect(lit).toHaveCount(1);
    // Clicking a toggle leaves the keyboard in the field: Esc still closes.
    await bar.getByTitle('Match case').click();
    await page.keyboard.press('Escape');
    await expect(bar).toBeHidden();
    await expect(page.locator('mark.find-hit')).toHaveCount(0);
  });

  test('regenerate with a note, then swipe between the two takes', async ({ page }) => {
    await openPorchChat(page);
    await action(lastRow(page), 'Regenerate').click();
    const dialog = page.getByTestId('regen-critique-dialog');
    await dialog.getByTestId('regen-critique-field').fill('a little warmer');
    await dialog.getByRole('button', { name: 'Regenerate' }).click();
    await waitIdle(page);
    const count = lastRow(page).locator('.swipe-count');
    await expect(count).toHaveText('2/2');
    await action(lastRow(page), 'Previous').click();
    await waitIdle(page);
    await expect(count).toHaveText('1/2');
  });

  // The buried-host regen (drift ledger #15a): a Scene Guest chime after the
  // host's reply moves the plain ⟳ off the host bubble; the desktop's second
  // ⟳ "Regenerate main character (removes the NPC’s reply)" then pops the
  // stale guest tail, regrows the host as a new swipe, and lets the chime
  // gate re-run. The stand-in backend's junk is not a chime verdict, so the
  // guest does not speak again — the row count returning to its pre-chime
  // value is the removal's proof.
  test('regenerate the main character under a guest chime drops the stale bubble', async ({ page }) => {
    await openRoute(page, '/');
    await page.locator('.lib-card', { hasText: 'Second Guest' }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);

    await sendLine(page, 'Evening, neighbor.');
    await waitIdle(page);
    await sendLine(page, '/join Porch Tester');
    await waitIdle(page);
    // Make the guest speak last on purpose: that buries the host reply and
    // the plain ⟳ can no longer reach it.
    await sendLine(page, '/speak Porch Tester');
    await waitIdle(page);

    // The guest enters with a line of their own AND speaks on /speak, so the
    // host sits under two chimes — let the page point at the bubble that
    // carries the affordance rather than assume an offset.
    const buried = page.locator(
      '.chat-messages .msg-row .msg-actions button[title="Regenerate main character (removes the NPC’s reply)"]',
    );
    await expect(buried).toBeVisible();
    await buried.click();
    const dialog = page.getByTestId('regen-critique-dialog');
    await dialog.getByRole('button', { name: 'Regenerate' }).click();
    await waitIdle(page);

    // The host came back as a second take (the regen merges an alternate
    // into the host's own bubble). The chime gate RE-RUNS after the regen
    // and Scene Guest admission is deliberately not serialized behind it
    // (the same race class as the ledger #16 wedge, minus the wedge), so
    // fresh chimes may land around the host row in varying shape — pin the
    // guaranteed outcome, not the transcript's length.
    const secondTake = rows(page).filter({
      has: page.locator('.swipe-count', { hasText: '2/2' }),
    });
    await expect(secondTake, 'the host reply regenerated as a second take').toHaveCount(1);
    await expect(secondTake.locator('.bubble.ai')).toBeVisible();
  });

  test('continue adds to the last reply', async ({ page }) => {
    await openPorchChat(page);
    const bubble = lastRow(page).locator('.bubble.ai');
    const before = (await bubble.innerText()).length;
    await action(lastRow(page), 'Continue').click();
    await waitIdle(page);
    await expect.poll(async () => (await bubble.innerText()).length).toBeGreaterThan(before);
  });

  test('inspect the prompt behind a reply', async ({ page }) => {
    await openPorchChat(page);
    await action(lastRow(page), 'Inspect prompt').click();
    const modal = page.locator('.ctxb-modal');
    await expect(modal).toContainText('This reply');
    await expect(modal).toContainText(/Total: \d+ \/ \d+ tokens/);
    await expect(modal.getByRole('button', { name: 'Refresh' })).toHaveCount(0);
    await modal.getByRole('button', { name: 'Close' }).click();
    await expect(modal).toBeHidden();
  });

  test('delete the last reply after confirming', async ({ page }) => {
    await openPorchChat(page);
    const n = await rows(page).count();
    await action(lastRow(page), 'Delete').click();
    // The page's warm confirm (no longer the browser's window.confirm).
    const confirm = page.locator('.drawer-backdrop .modal').filter({ hasText: 'Delete Message' });
    await confirm.getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(rows(page)).toHaveCount(n - 1);
  });

  test('switch to a new chat and back again', async ({ page }) => {
    await openPorchChat(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    await expect(rows(page)).toHaveCount(1);

    await openConversations(page);
    await page.locator('.conv-item:not(.active)').filter({ hasText: /messages/ }).first().click();
    await waitIdle(page);
    await expect(rows(page).filter({ hasText: 'I sit on the porch swing instead.' })).toHaveCount(1);
  });
});

test('the sidebar walks its sections in the desktop order at every width', async ({ page }) => {
  await openPorchChat(page);
  await openSidebar(page);
  const panel = sidebarPanel(page);
  // The tools snapshot fills the later cards; wait for the first one that
  // needs it, then read the whole tree.
  await expect(panel.locator('.state-card')).toBeVisible();
  const order = await panel
    .locator('.insight-section[data-id]')
    .evaluateAll((els) => els.map((el) => el.getAttribute('data-id')));
  // 1:1: no cast, no Director; the window's order otherwise (one-chat-ux PR 1).
  expect(order).toEqual([
    'portrait',
    'one_shot_eval',
    'tool_calling_pill',
    'author_note',
    'wiki',
    'character_state',
    'journal_memory',
    'objectives',
    'story_tools',
  ]);
  // The Character State card carries the window's leaves, in order.
  const state = panel.locator('.state-card');
  await expect(state).toContainText('Short-Term Bond');
  await expect(state).toContainText('Long-Term Bond');
  await expect(state).toContainText('Trust');
  await expect(state).toContainText('Needs');
  await expect(state).toContainText('Pockets & Wardrobe');
  const stateText = (await state.innerText()).replace(/\s+/g, ' ');
  expect(stateText.indexOf('Short-Term Bond')).toBeLessThan(stateText.indexOf('Needs'));
  expect(stateText.indexOf('Needs')).toBeLessThan(stateText.indexOf('Pockets & Wardrobe'));

  if (!isWide()) {
    // Full screen on a phone, with the chat's title and Close at the top.
    await expect(page.locator('.chat-sidebar-drawer-title')).toHaveText('Porch Tester');
    await closeSidebar(page);
    await expect(page.locator('.chat-sidebar-backdrop')).toHaveAttribute('aria-hidden', 'true');
  }
});

test('both trust bars follow the character in the sidebar', { tag: SERIAL }, async ({ page }, info) => {
  const previous = await (await page.request.get('/api/settings')).json() as {
    appearance: { themeId: string };
    theme: { mode: string };
  };
  const setTheme = (themeId: string, darkMode: boolean) =>
    page.request.post('/api/settings', { data: { themeId, darkMode } });
  const width = isWide() ? 1440 : 400;
  await page.setViewportSize({ width, height: 950 });
  const showLadder = async (state: Locator, label: string, expected: string, capture?: string) => {
    const bar = state.locator('.stat').filter({ has: page.getByText(label, { exact: true }) });
    await bar.scrollIntoViewIfNeeded();
    if (isWide()) {
      await bar.hover();
    } else {
      await bar.dispatchEvent('pointerdown', { pointerType: 'touch' });
    }
    const tip = page.getByRole('tooltip');
    await expect(tip).toContainText(expected);
    await expect(tip).toBeInViewport();
    if (!isWide()) await bar.dispatchEvent('pointerup', { pointerType: 'touch' });
    if (capture) await page.screenshot({ path: info.outputPath(capture), animations: 'disabled' });
    await page.keyboard.press('Escape');
    await expect(tip).toHaveCount(0);
    if (isWide()) await page.mouse.move(0, 0);
  };
  const library = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
  const cast = library.filter((card) => card.name === 'Porch Tester' || card.name === 'Second Guest');
  const groupResponse = await page.request.post('/api/groups', {
    data: { name: 'Trust Review', memberIds: cast.map((card) => card.id), realism: { enabled: true } },
  });
  expect(groupResponse.ok()).toBe(true);
  const { id: groupId } = await groupResponse.json() as { id: string };
  try {
    for (const dark of [true, false]) {
      expect((await setTheme('midnight', dark)).ok()).toBe(true);
      await openPorchChat(page);
      await openSidebar(page);
      const state = sidebarPanel(page).locator('.state-card');
      const names = state.locator('.stat-head > span:first-child');
      await expect(names.nth(2)).toHaveText('Short-Term Trust');
      await expect(names.nth(3)).toHaveText('Long-Term Trust');
      await expect(state.locator('.stat').filter({ hasText: 'Short-Term Trust' }).locator('.muted')).toHaveText(/\d+\/\d+$/);
      const longTrust = state.locator('.stat').filter({ hasText: 'Long-Term Trust' });
      await expect(longTrust).toContainText('Neutral');
      await longTrust.scrollIntoViewIfNeeded();
      await expect(longTrust).toBeInViewport();
      await expect(state.getByText('Short-Term Trust', { exact: true })).toBeInViewport();
      await page.screenshot({
        path: info.outputPath(`trust-solo-${width}-${dark ? 'dark' : 'light'}.png`),
        animations: 'disabled',
      });
      await showLadder(state, 'Short-Term Bond', 'Highest rung · Devoted');
      await showLadder(state, 'Long-Term Bond', 'Highest rung · Soulmate / Devoted');
      await showLadder(state, 'Long-Term Trust', 'points to Familiar');
      await showLadder(state, 'Short-Term Trust', 'Highest rung · Blind Trust', `ladder-solo-${width}-${dark ? 'dark' : 'light'}.png`);
      expect((await page.request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
      await openRoute(page, '/chat');
      await waitIdle(page);
      await openSidebar(page);
      const groupState = sidebarPanel(page).locator('.state-card');
      await expect(groupState.locator('.stat').filter({ hasText: 'Short-Term Trust' }).locator('.muted')).toHaveText(/\d+\/\d+$/);
      const groupLongTrust = groupState.getByText('Long-Term Trust', { exact: true });
      await groupLongTrust.scrollIntoViewIfNeeded();
      await expect(groupLongTrust).toBeInViewport();
      await expect(groupState.getByText('Short-Term Trust', { exact: true })).toBeInViewport();
      await page.screenshot({
        path: info.outputPath(`trust-group-${width}-${dark ? 'dark' : 'light'}.png`),
        animations: 'disabled',
      });
      await showLadder(groupState, 'Short-Term Trust', 'Highest rung · Blind Trust', `ladder-group-${width}-${dark ? 'dark' : 'light'}.png`);
    }
  } finally {
    expect((await page.request.post(`/api/groups/${groupId}/delete`)).ok()).toBe(true);
    expect((await setTheme(previous.appearance.themeId, previous.theme.mode === 'dark')).ok()).toBe(true);
  }
});

test('Classic Trust in Porch Life restores the single Trust bar', { tag: SERIAL }, async ({ page }, info) => {
  const options = await (await page.request.get('/api/settings')).json() as {
    appearance: { themeId: string };
    theme: { mode: string };
    realism: { classicTrustEnabled: boolean };
  };
  const width = isWide() ? 1440 : 400;
  await page.setViewportSize({ width, height: 950 });
  const openPorchLife = async () => {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    return page.getByTestId('porch-life-card');
  };
  const library = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
  const cast = library.filter((card) => card.name === 'Porch Tester' || card.name === 'Second Guest');
  const made = await page.request.post('/api/groups', {
    data: { name: 'Classic Trust Review', memberIds: cast.map((card) => card.id), realism: { enabled: true } },
  });
  expect(made.ok()).toBe(true);
  const { id: groupId } = await made.json() as { id: string };
  try {
    const initial = await page.request.post('/api/settings', { data: { realism: { classicTrustEnabled: false } } });
    expect(initial.ok()).toBe(true);
    for (const dark of [true, false]) {
      const scheme = dark ? 'dark' : 'light';
      expect((await page.request.post('/api/settings', { data: { themeId: 'midnight', darkMode: dark } })).ok()).toBe(true);
      const settings = await openPorchLife();
      const classic = settings.getByRole('switch', { name: 'Classic Trust', exact: true });
      const engine = settings.getByRole('switch', { name: 'Realism Engine', exact: true });
      const needs = settings.getByRole('switch', { name: 'Needs', exact: true });
      await expect(classic).not.toBeChecked();
      const order = await Promise.all([engine, classic, needs].map((control) => control.boundingBox()));
      expect(order[0]!.y).toBeLessThan(order[1]!.y);
      expect(order[1]!.y).toBeLessThan(order[2]!.y);
      await classic.check();
      await expect.poll(async () => {
        const saved = await (await page.request.get('/api/settings')).json() as typeof options;
        return saved.realism.classicTrustEnabled;
      }).toBe(true);
      await classic.scrollIntoViewIfNeeded();
      await page.screenshot({ path: info.outputPath(`classic-trust-settings-${width}-${scheme}.png`), animations: 'disabled' });

      await openPorchChat(page);
      await openSidebar(page);
      const state = sidebarPanel(page).locator('.state-card');
      const trust = state.getByText('Trust', { exact: true });
      await trust.scrollIntoViewIfNeeded();
      await expect(trust).toBeInViewport();
      await expect(state.getByText('Short-Term Trust', { exact: true })).toHaveCount(0);
      await expect(state.getByText('Long-Term Trust', { exact: true })).toHaveCount(0);
      await page.screenshot({ path: info.outputPath(`classic-trust-chat-${width}-${scheme}.png`), animations: 'disabled' });

      expect((await page.request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
      await openRoute(page, '/chat');
      await waitIdle(page);
      await openSidebar(page);
      const groupState = sidebarPanel(page).locator('.state-card');
      const groupTrust = groupState.getByText('Trust', { exact: true });
      await groupTrust.scrollIntoViewIfNeeded();
      await expect(groupTrust).toBeInViewport();
      await expect(groupState.getByText('Long-Term Trust', { exact: true })).toHaveCount(0);
      await page.screenshot({ path: info.outputPath(`classic-trust-group-${width}-${scheme}.png`), animations: 'disabled' });

      const savedCard = await openPorchLife();
      const storedToggle = savedCard.getByRole('switch', { name: 'Classic Trust', exact: true });
      await expect(storedToggle).toBeChecked();
      await storedToggle.uncheck();
      await expect.poll(async () => {
        const saved = await (await page.request.get('/api/settings')).json() as typeof options;
        return saved.realism.classicTrustEnabled;
      }).toBe(false);
      await openPorchChat(page);
      await openSidebar(page);
      await expect(sidebarPanel(page).getByText('Long-Term Trust', { exact: true })).toBeVisible();
    }
  } finally {
    await page.request.post('/api/settings', {
      data: {
        themeId: options.appearance.themeId,
        darkMode: options.theme.mode === 'dark',
        realism: { classicTrustEnabled: options.realism.classicTrustEnabled },
      },
    });
    await page.request.post(`/api/groups/${groupId}/delete`);
  }
});

// Serial: the note and its switch belong to the Porch Tester chat the other
// journeys share, so the finally puts them back (on, and blank).
test("the Author's Note switch greys the note, keeps its text, and holds across a reload", { tag: SERIAL }, async ({ page, request }) => {
  // The standalone request context: a page.request POST from WebKit hung here
  // while the same POST over plain HTTP answered at once.
  const reset = () =>
    request.post('/api/chat/author-note', { data: { authorNote: '', strength: 4, enabled: true } });
  const noteCard = async () => {
    await openSidebar(page);
    const panel = sidebarPanel(page);
    // The drawer fills once the tools snapshot lands, as in the order journey.
    await expect(panel.locator('.state-card')).toBeVisible();
    const card = panel.locator('.insight-section[data-id="author_note"] details');
    // Open it directly: the drag grip sits over the chevron.
    await card.evaluate((d) => {
      (d as HTMLDetailsElement).open = true;
    });
    return card;
  };
  // A run that timed out never reached its finally: start from on and blank,
  // before the page opens, so the blank never lands on top of the typing.
  await reset();
  await openPorchChat(page);
  try {
    let card = await noteCard();
    await card.locator('.note-input').fill('Keep the evening slow.');
    await card.getByRole('button', { name: 'Save note' }).click();
    await expect(card.getByTestId('author-note-switch')).toBeChecked();
    // Tap the switch's label, as a finger does: on a phone its enlarged tap
    // area (touch.css) covers the checkbox.
    await card.locator('summary .card-switch').click();
    await expect(card.getByTestId('author-note-switch')).not.toBeChecked();
    await expect(card.getByTestId('author-note-body')).toHaveClass(/note-off/);
    await expect(card.getByTestId('author-note-sub')).toHaveText('off');
    await expect(card).toHaveAttribute('open', '');

    await page.reload();
    await waitIdle(page);
    card = await noteCard();
    await expect(card.getByTestId('author-note-switch')).not.toBeChecked();
    await expect(card.locator('.note-input')).toHaveValue('Keep the evening slow.');
    await expect(card.getByTestId('author-note-body')).toHaveClass(/note-off/);
  } finally {
    await reset();
  }
});

// Serial, and Memory put back as it was: the links only show while Memory is
// on, and that switch is the app-wide setting the other journeys share.
test('the Memory section: pick memory sources and keep a Data Bank, as on the desktop', { tag: SERIAL }, async ({ page }) => {
  await openPorchChat(page);
  await openSidebar(page);
  const memorySection = async () => {
    const panel = sidebarPanel(page);
    const jm = panel.locator('.insight-section[data-id="journal_memory"] details').first();
    if (!(await jm.evaluate((d) => (d as HTMLDetailsElement).open))) await jm.locator('summary').first().click();
    const mem = panel.locator('details.tool-section', { has: page.locator(':scope > summary', { hasText: /^Memory$/ }) });
    if (!(await mem.evaluate((d) => (d as HTMLDetailsElement).open))) await mem.locator(':scope > summary').click();
    return mem;
  };
  // Start and end with no memory sources picked, whatever an earlier run left.
  const clearSources = async () => {
    const src = await (await page.request.get('/api/chat/tools/memory/sources')).json();
    for (const id of (src.selected ?? []) as string[]) {
      const r = await page.request.post('/api/chat/tools/memory/sources', { data: { id, selected: false } });
      expect(r.ok(), `clearing memory source ${id}: ${r.status()}`).toBe(true);
    }
  };
  await clearSources();
  await page.reload();
  await waitIdle(page);
  await openSidebar(page);
  const memory = await memorySection();
  const use = memory.getByLabel('Use memory (RAG)');
  // The app's real setting, not the box before the tools snapshot lands (it
  // reads unchecked until then, and a click would turn Memory off).
  const tools = await (await page.request.get('/api/chat/tools')).json();
  const wasOn = tools.memory.ragEnabled === true;
  await expect(use).toBeChecked({ checked: wasOn });
  if (!wasOn) {
    await use.click();
    await expect(use).toBeChecked();
  }
  try {
    // The links, in the desktop leaf's order.
    const links = memory.locator('.memory-link');
    await expect(links).toHaveText(['Settings', 'Sources', 'Data Bank']);

    // Sources: wait for the save before testing that the choice survives reload.
    // The badge updates optimistically, so it can change before the POST completes.
    await links.nth(1).click();
    const first = memory.getByRole('checkbox', { name: /^Include memories from / }).first();
    const [saved] = await Promise.all([
      page.waitForResponse((response) =>
        response.request().method() === 'POST' &&
        new URL(response.url()).pathname === '/api/chat/tools/memory/sources',
      ),
      first.check(),
    ]);
    expect(saved.ok()).toBe(true);
    const { id: sourceId } = saved.request().postDataJSON() as { id: string };
    expect((await saved.json()).selected).toEqual([sourceId]);
    await expect(links.nth(1)).toHaveText('Sources (1)');
    await page.reload();
    await waitIdle(page);
    await openSidebar(page);
    // The reload folds the sections again; open them before using the links.
    const after = await memorySection();
    const linksAfter = after.locator('.memory-link');
    await expect(linksAfter.nth(1)).toHaveText('Sources (1)');
    await linksAfter.nth(1).click();
    await after.getByRole('checkbox', { name: /^Include memories from / }).first().uncheck();
    await expect(linksAfter.nth(1)).toHaveText('Sources');

    // Data Bank: add an entry, see it listed, delete it.
    await linksAfter.nth(2).click();
    const bank = page.getByRole('dialog', { name: 'Data Bank' });
    await expect(bank).toContainText('No entries yet');
    await bank.getByRole('button', { name: 'Add Entry' }).click();
    await bank.getByLabel('Title').fill('Gate');
    await bank.getByLabel('Content').fill('The garden gate is blue.');
    await bank.getByRole('button', { name: 'Save' }).click();
    await expect(bank).toContainText('Gate');
    await expect(bank).toContainText('1 entries');
    await bank.getByRole('button', { name: 'Delete Gate' }).click();
    await expect(bank).toContainText('No entries yet');
    await bank.getByRole('button', { name: 'Close' }).click();
    await expect(bank).toBeHidden();
  } finally {
    await clearSources();
    if (!wasOn) {
      const box = (await memorySection()).getByLabel('Use memory (RAG)');
      await box.click();
      await expect(box).not.toBeChecked();
    }
  }
});

test('a setting survives a reload', async ({ page }) => {
  await openRoute(page, '/settings');
  const toggle = page.getByLabel('Follow streaming replies');
  const was = await toggle.isChecked();
  await toggle.setChecked(!was);
  await page.waitForLoadState('networkidle');
  await page.reload();
  await expect(page.getByLabel('Follow streaming replies')).toBeChecked({ checked: !was });
  await page.getByLabel('Follow streaming replies').setChecked(was);
  await page.waitForLoadState('networkidle');
});

test('edit a character, save, and nothing else on the card is lost', async ({ page }) => {
  const list = (await (await page.request.get('/api/characters')).json()) as { id: string; name: string }[];
  const id = list.find((c) => c.name === 'Porch Tester')!.id;
  const detail = async () =>
    (await (await page.request.get(`/api/characters/${id}/detail`)).json()) as {
      tags: string[];
      alternateGreetings?: string[];
      firstMessage: string;
    };
  const before = await detail();
  // Tags are the desktop's chip field now ("Add a tag..." + Enter) and the
  // button is the desktop's "Save" (PR 5: the web editor matches the desktop).
  const tag = `journey-${test.info().project.name}`.toLowerCase();

  await openRoute(page, `/edit/${id}`);
  const addTag = page.getByPlaceholder('Add a tag...').first();
  await addTag.fill(tag);
  await addTag.press('Enter');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.getByRole('button', { name: /Saving/ })).toHaveCount(0);

  await openRoute(page, `/edit/${id}`);
  await expect(page.getByRole('button', { name: `Remove tag ${tag}` })).toBeVisible();
  expect((await detail()).tags).toContain(tag);
  const after = await detail();
  expect(after.alternateGreetings).toEqual(before.alternateGreetings);
  expect(after.firstMessage).toBe(before.firstMessage);
});

// The AI creator's Greetings step (#370) on a character made for this test,
// so Porch Tester's greetings (which the conversation journeys read) are left
// alone; the character is deleted whatever happens. The stand-in backend
// writes every greeting as FPAI_REPLY.
test('the creator\'s Greetings step: a steered rewrite, an edit, a delete and an add are saved', async ({
  page,
}) => {
  const created = await page.request.post('/api/characters/create', {
    data: {
      name: `Greeting Journey ${test.info().project.name}`,
      firstMessage: '*The lamp turns.* "You came."',
      alternateGreetings: ['A storm on the jetty.', 'Fog over the harbor.'],
    },
  });
  expect(created.ok(), `create: ${created.status()}`).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  const detail = async () =>
    (await (await page.request.get(`/api/characters/${id}/detail`)).json()) as {
      firstMessage: string;
      alternateGreetings: string[];
    };
  try {
    await openRoute(page, `/create-ai?greetings=${id}`);
    await expect(page.getByTestId('greetings-step')).toBeVisible();
    const count = page.getByTestId('greeting-count');
    await expect(count).toHaveText('2 of 5');

    // A steered rewrite of the first message is written and saved.
    const first = page.getByTestId('greeting-card-0');
    await first.getByLabel('Steer the rewrite (optional)').fill('start at the harbor at dawn');
    await first.getByRole('button', { name: 'Regenerate' }).click();
    await expect(first.getByLabel('First message text')).toHaveValue(REPLY, { timeout: 60_000 });
    await expect.poll(async () => (await detail()).firstMessage).toBe(REPLY);

    // An alternate edited in place is saved once typing pauses.
    await page.getByTestId('greeting-card-1').getByLabel('Alternate 1 text').fill('A calm morning on the jetty.');
    await expect.poll(async () => (await detail()).alternateGreetings[0]).toBe('A calm morning on the jetty.');

    // Delete takes alternate 2 off the card.
    await page.getByTestId('greeting-card-2').getByRole('button', { name: 'Delete alternate 2' }).click();
    await expect(count).toHaveText('1 of 5');
    await expect.poll(async () => (await detail()).alternateGreetings).toEqual(['A calm morning on the jetty.']);

    // Add another writes a new one straight away.
    await page.getByRole('button', { name: 'Add another greeting' }).click();
    await expect(count).toHaveText('2 of 5', { timeout: 60_000 });
    await expect(page.getByTestId('greeting-card-2').getByLabel('Alternate 2 text')).toHaveValue(REPLY);
    await expect
      .poll(async () => (await detail()).alternateGreetings)
      .toEqual(['A calm morning on the jetty.', REPLY]);

    // Greetings is no longer the last step: Realism, then Review (PR 8d),
    // whose Save & Finish closes the creator at Home.
    await page.getByRole('button', { name: /Next: Realism/ }).click();
    await page.getByRole('button', { name: /Next: Review/ }).click();
    await expect(page.getByRole('heading', { name: 'Review' })).toBeVisible();
    await page.getByRole('button', { name: /Save & Finish/ }).click();
    await expect(page).toHaveURL(/\/$/);
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
  }
});

// The creator's Profile step, through a real create: the stand-in backend
// answers each creator stage (integration_test/support/fake_backend_chargen),
// so Generate stops at the profile with nothing saved; a steered rewrite
// streams in and lands; Re-read puts back the facts the profile implies; a
// reload finds the pause again; Next writes the rest and lands on the
// Greetings step with no "profile changed" hint and the two review cards.
// The character is deleted whatever happens.
test('the creator\'s Profile step: pause, steer a rewrite, re-read, reload, then Next', async ({ page, allowHttp }) => {
  // The sandbox has no image engine; the Review rail's readiness probe may
  // answer 500 there (the Realism journey notes the same class).
  allowHttp(
    (url, status) =>
      (status === 500 && /\/api\/image\/studio\/ready/.test(url)) ||
      // Known race (docs/design/known-flakes.md): the Review probe can 404
      // while the library catches up with a character this journey just saved.
      (status === 404 && /\/api\/chargen\/review/.test(url)),
  );
  const name = `Profile Journey ${test.info().project.name}`;
  let id = '';
  try {
    await openRoute(page, '/create-ai');
    await page.locator('.cg-field', { hasText: 'Name' }).locator('input').fill(name);
    await page.getByRole('button', { name: /Quick Create/ }).click();
    await page.getByRole('button', { name: /^Next: Details/ }).click();
    await page.getByLabel('Concept').fill('A lighthouse keeper on a wet rock.');
    await page.getByRole('button', { name: /^Next: Output/ }).click();
    await page.getByRole('button', { name: /^Next: Generate/ }).click();
    await page.getByRole('button', { name: /Generate character/ }).click();

    const step = page.getByTestId('profile-step');
    await expect(step).toBeVisible({ timeout: 120_000 });
    await expect(page).toHaveURL(/profile=pending/);
    const description = page.getByLabel('Description text');
    await expect(description).toHaveValue(/tall and windburnt/);
    const facts = page.getByTestId('facts-card');
    const occupation = facts.locator('.cg-field', { hasText: 'OCCUPATION' }).locator('input');
    await expect(occupation).toHaveValue('lighthouse keeper');
    const library = (await (await page.request.get('/api/characters')).json()) as { name: string }[];
    expect(library.some((c) => c.name === name), 'nothing is saved before Next').toBe(false);

    // A steered rewrite streams into the boxes and lands.
    await page.locator('#cg-profile-steer').fill('Does not follow the Tsundere personality type');
    await page.getByRole('button', { name: 'Rewrite the profile' }).click();
    await expect(page.getByTestId('profile-card-description')).toContainText('Writing…', { timeout: 30_000 });
    await expect(facts).toContainText('Re-read after the rewrite');
    await expect(description).toHaveValue(/rewritten the way the author asked/, { timeout: 60_000 });

    // Re-read puts back what the profile implies.
    await occupation.fill('baker');
    await facts.getByRole('button', { name: 'Re-read from the profile' }).click();
    await expect(occupation).toHaveValue('lighthouse keeper', { timeout: 60_000 });

    // A reload finds the pause again, with the rewritten profile.
    await page.reload();
    await expect(step).toBeVisible({ timeout: 20_000 });
    await expect(description).toHaveValue(/rewritten the way the author asked/);

    // Next writes the rest and lands on Greetings.
    await page.getByRole('button', { name: /^Next: Greetings/ }).click();
    await expect(page.getByTestId('greetings-step')).toBeVisible({ timeout: 120_000 });
    id = new URL(page.url().replace('/#/', '/')).searchParams.get('greetings') ?? '';
    expect(id, 'the saved character is in the URL').not.toBe('');
    await expect(page.getByTestId('creator-hint')).toHaveCount(0);
    // The review cards live in the Review step now (PR 8d).
    await page.getByRole('button', { name: /Next: Realism/ }).click();
    await page.getByRole('button', { name: /Next: Review/ }).click();
    await expect(page.getByRole('heading', { name: 'Review' })).toBeVisible();
    await expect(page.getByTestId('review-example-dialogue')).toContainText('Mind the third step');
    await expect(page.getByTestId('review-lorebook')).toContainText('2 entries');
    const after = (await (await page.request.get('/api/chargen/profile')).json()) as { pending: unknown };
    expect(after.pending, 'the pause is gone once the card is saved').toBeNull();
  } finally {
    if (id) {
      const gone = await page.request.post(`/api/characters/${id}/delete`);
      expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
    }
  }
});

// The Interview card on the Output step, through a real create (the
// stand-in backend answers every interview question): edit a question,
// remove one, add your own and drag it to the top, switch to the third
// person; the Profile step's transcript asks exactly that list, in that
// order, the standard questions worded for the third person. Back on
// Output, Reset is the standard eleven again. Next saves the character so
// nothing is left waiting on the relay; it is deleted whatever happens.
test('the creator\'s Interview card: edit, remove, add and drag a question, then the transcript asks them', async ({
  page,
}) => {
  const name = `Interview Journey ${test.info().project.name}`;
  const EDITED = 'What would the keeper trade the lamp for, if anyone asked?';
  const CUSTOM = 'Which ship does the keeper still watch for every night?';
  let id = '';
  try {
    await openRoute(page, '/create-ai');
    await page.locator('.cg-field', { hasText: 'Name' }).locator('input').fill(name);
    await page.getByRole('button', { name: /Quick Create/ }).click();
    await page.getByRole('button', { name: /^Next: Details/ }).click();
    await page.getByLabel('Concept').fill('A lighthouse keeper on a wet rock.');
    await page.getByRole('button', { name: /^Next: Output/ }).click();

    const card = page.getByTestId('interview-card');
    const rows = card.getByTestId('interview-row');
    const question = (n: number) => card.getByLabel(`Question ${n}`, { exact: true });
    await expect(rows).toHaveCount(11);
    await expect(question(1)).toBeEnabled();
    await expect(card.getByText('Answered in first person, present')).toBeVisible();

    // Edit the second question: it is kept as written.
    await question(2).fill(EDITED);
    await expect(rows.nth(1).getByText('Edited · kept as written')).toBeVisible();

    // Remove the sixth (the one about being cornered).
    await expect(question(6)).toHaveValue(/cornered/);
    await card.getByRole('button', { name: 'Remove question 6', exact: true }).click();
    await expect(rows).toHaveCount(10);

    // Add one of your own, then drag it by its handle to the top. Held at
    // the top of the scrolling column, the page scrolls on under it.
    await card.getByRole('button', { name: 'Add a question' }).click();
    await expect(rows).toHaveCount(11);
    await question(11).fill(CUSTOM);
    const handle = card.getByRole('button', { name: 'Move question 11', exact: true });
    await handle.scrollIntoViewIfNeeded();
    const grip = (await handle.boundingBox())!;
    const column = (await page.locator('.cg-content').boundingBox())!;
    await page.mouse.move(grip.x + grip.width / 2, grip.y + grip.height / 2);
    await page.mouse.down();
    await page.mouse.move(grip.x + grip.width / 2, column.y + 8, { steps: 12 });
    await expect(question(1)).toHaveValue(CUSTOM, { timeout: 15_000 });
    await page.mouse.up();
    await expect(question(3)).toHaveValue(EDITED);

    // Third person: the standard questions are worded again, the edited and
    // the custom ones stay as written.
    await page.getByRole('button', { name: 'Third person', exact: true }).click();
    await expect(card.getByText('Answered in third person, present')).toBeVisible();
    await expect(question(2)).toHaveValue(/^How does .+ talk\?/);
    await expect(question(1)).toHaveValue(CUSTOM);
    await expect(question(3)).toHaveValue(EDITED);

    await page.getByRole('button', { name: /^Next: Generate/ }).click();
    await page.getByRole('button', { name: /Generate character/ }).click();
    const step = page.getByTestId('profile-step');
    await expect(step).toBeVisible({ timeout: 120_000 });

    // The transcript asked the list as it was left. Quick mode sets no
    // relationship and 18+ is off, so the two conditional rows are not asked.
    await step.getByRole('button', { name: /Interview transcript/ }).click();
    await expect(step).toContainText('9 questions, read only');
    const transcript = await page.getByTestId('interview-transcript').innerText();
    const asked = transcript.split('\n').filter((l) => l.startsWith('Q: '));
    expect(asked).toHaveLength(9);
    expect(asked[0]).toBe(`Q: ${CUSTOM}`);
    expect(asked[1]).toMatch(/^Q: How does .+ talk\?/);
    expect(asked[2]).toBe(`Q: ${EDITED}`);
    expect(asked.some((q) => q.includes('cornered')), 'the removed question is not asked').toBe(false);
    expect(asked.filter((q) => /\byou\b/i.test(q)), 'every question is in the third person').toEqual([]);

    // Next writes the rest and saves the character.
    await page.getByRole('button', { name: /^Next: Greetings/ }).click();
    await expect(page.getByTestId('greetings-step')).toBeVisible({ timeout: 120_000 });
    id = new URL(page.url().replace('/#/', '/')).searchParams.get('greetings') ?? '';
    expect(id, 'the saved character is in the URL').not.toBe('');

    // Back on Output, Reset brings the standard eleven back.
    await page.locator('.step-dot', { hasText: 'Output' }).click();
    await expect(rows).toHaveCount(11);
    await card.getByRole('button', { name: 'Reset to the standard questions' }).click();
    await expect(rows).toHaveCount(11);
    await expect(card.getByText('Edited · kept as written')).toHaveCount(0);
    await expect(question(1)).toHaveValue(/^How does .+ talk\?/);
    await expect(card.getByTestId('interview-count')).toHaveText(/^11 of 12 · /);
    const after = (await (await page.request.get('/api/chargen/profile')).json()) as { pending: unknown };
    expect(after.pending, 'nothing is left waiting on the relay').toBeNull();
  } finally {
    if (id) {
      const gone = await page.request.post(`/api/characters/${id}/delete`);
      expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
    }
  }
});

// The skip switch: switching "Interview this character" off asks nothing —
// the eleven rows stay on screen, dimmed, and the count caption says so;
// the Profile step has no interview transcript row; and the review card
// at the foot of the Greetings step, read back through the card's stamp,
// says the answers came straight from the settings. The character is
// deleted whatever happens.
test('the creator\'s Interview card switches off: no interview, and the stamp remembers', async ({
  page,
  allowHttp,
}) => {
  // The sandbox has no image engine; the Review rail's readiness probe may
  // answer 500 there (the Realism journey notes the same class).
  allowHttp(
    (url, status) =>
      (status === 500 && /\/api\/image\/studio\/ready/.test(url)) ||
      // Known race (docs/design/known-flakes.md): the Review probe can 404
      // while the library catches up with a character this journey just saved.
      (status === 404 && /\/api\/chargen\/review/.test(url)),
  );
  const name = `Interview Skip Journey ${test.info().project.name}`;
  let id = '';
  try {
    await openRoute(page, '/create-ai');
    await page.locator('.cg-field', { hasText: 'Name' }).locator('input').fill(name);
    await page.getByRole('button', { name: /Quick Create/ }).click();
    await page.getByRole('button', { name: /^Next: Details/ }).click();
    await page
      .getByLabel('Concept')
      .fill('A lighthouse keeper on a wet rock. Thirty years on one lamp, no illusions left, tea at midnight.');
    await page.getByRole('button', { name: /^Next: Output/ }).click();

    const card = page.getByTestId('interview-card');
    await expect(card.getByTestId('interview-row')).toHaveCount(11);
    await card.getByRole('switch', { name: 'Interview this character' }).setChecked(false);
    await expect(card.getByTestId('interview-count')).toContainText('no interview');
    await expect(card.getByTestId('interview-rows')).toHaveClass(/dimmed/);

    await page.getByRole('button', { name: /^Next: Generate/ }).click();
    await page.getByRole('button', { name: /Generate character/ }).click();
    const step = page.getByTestId('profile-step');
    await expect(step).toBeVisible({ timeout: 120_000 });
    await expect(step.getByRole('button', { name: /Interview transcript/ })).toHaveCount(0);

    // Next writes the rest and saves the character.
    await page.getByRole('button', { name: /^Next: Greetings/ }).click();
    await expect(page.getByTestId('greetings-step')).toBeVisible({ timeout: 120_000 });
    id = new URL(page.url().replace('/#/', '/')).searchParams.get('greetings') ?? '';
    expect(id, 'the saved character is in the URL').not.toBe('');

    // The stamp says no unconditional question was asked, so the review
    // card's subtitle stops crediting an interview that never ran. The cards
    // live in the Review step now (PR 8d).
    await page.getByRole('button', { name: /Next: Realism/ }).click();
    await page.getByRole('button', { name: /Next: Review/ }).click();
    await expect(page.getByRole('heading', { name: 'Review' })).toBeVisible();
    await expect(page.getByTestId('review-example-dialogue')).toContainText('straight from your settings');
  } finally {
    if (id) {
      const gone = await page.request.post(`/api/characters/${id}/delete`);
      expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
    }
  }
});

// Creator templates through the real relay and library: a template made on
// the desktop (written here through the relay, with the desktop-only art
// style, the third person and an edited interview question) loads on the
// phone with the typed name left alone; saved back under its own name (the
// replace caption shows) it keeps the art style; then it is renamed and
// deleted through its ⋯ menu. Anything left is deleted whatever happens.
test('creator templates: load a desktop-made template, save it back, rename and delete it', async ({ page }) => {
  const project = test.info().project.name;
  const NAME = `Templates Journey ${project}`;
  const RENAMED = `${NAME} renamed`;
  const EDITED = 'What does the keeper hear in the fog that nobody else does?';
  // The slug rule for a plain ASCII name (templatesApi.ts has the whole rule).
  const slugOf = (name: string) => (name.toLowerCase().match(/[a-z0-9]+/g) ?? []).join('-');
  type Listed = { slug: string; name: string; form: Record<string, unknown> };
  const list = async () =>
    ((await (await page.request.get('/api/chargen/templates')).json()) as { templates: Listed[] }).templates;
  try {
    const made = await page.request.put(`/api/chargen/templates/${slugOf(NAME)}`, {
      data: {
        name: NAME,
        form: {
          mode: 'guided',
          artStyle: 'Watercolor',
          narrativePerspective: 'third',
          narrativeTense: 'past',
          guidedVision: 'A lighthouse keeper on a rock off a small harbor town.',
          interviewQuestions: [
            { key: 'voice', text: EDITED, condition: null },
            { key: 'wants', text: null, condition: null },
          ],
        },
      },
    });
    expect(made.ok(), `PUT the desktop template: ${made.status()}`).toBe(true);

    await openRoute(page, '/create-ai');
    const nameField = page.locator('.cg-field', { hasText: 'Name' }).locator('input').first();
    await nameField.fill('Maren Holt');
    const picker = page.getByTestId('template-picker');
    await picker.getByRole('button', { name: NAME, exact: true }).click();
    await expect(picker.getByTestId('template-tile').filter({ hasText: NAME }).first()).toHaveClass(/\bon\b/);
    await expect(page.getByRole('button', { name: /Guided Creator/ })).toHaveAttribute('aria-pressed', 'true');
    await expect(nameField).toHaveValue('Maren Holt');

    await page.getByRole('button', { name: /^Next: Details/ }).click();
    await expect(page.getByLabel('Your vision')).toHaveValue('A lighthouse keeper on a rock off a small harbor town.');
    await page.getByRole('button', { name: /^Next: Output/ }).click();
    await expect(page.getByRole('button', { name: 'Third person', exact: true })).toHaveClass(/\bon\b/);
    await expect(page.getByRole('button', { name: 'Past', exact: true })).toHaveClass(/\bon\b/);
    const card = page.getByTestId('interview-card');
    await expect(card.getByText('Answered in third person, past')).toBeVisible();
    await expect(card.getByTestId('interview-row')).toHaveCount(2);
    await expect(card.getByLabel('Question 1', { exact: true })).toHaveValue(EDITED);
    await expect(card.getByTestId('interview-row').first().getByText('Edited · kept as written')).toBeVisible();

    // Save it back under the same name: the dialog says it replaces it.
    const bar = page.getByTestId('template-save');
    await expect(bar.getByText(`Started from: ${NAME}`)).toBeVisible();
    await bar.getByRole('button', { name: 'Save as template' }).click();
    const save = page.getByRole('dialog', { name: 'Save as a template' });
    await expect(save.getByLabel('TEMPLATE NAME')).toHaveValue(NAME);
    await expect(save.getByText('A template with this name already exists. Saving replaces it.')).toBeVisible();
    await save.getByRole('button', { name: 'Save template', exact: true }).click();
    await expect(save).toHaveCount(0);
    await expect
      .poll(async () => (await list()).find((t) => t.slug === slugOf(NAME))?.form.artStyle, {
        message: 'the desktop-only art style survives the phone save',
      })
      .toBe('Watercolor');
    const saved = (await list()).find((t) => t.slug === slugOf(NAME))!;
    expect(saved.form).toMatchObject({ mode: 'guided', narrativePerspective: 'third', narrativeTense: 'past' });
    expect((saved.form.interviewQuestions as { key: string; text: string | null }[])[0]).toMatchObject({
      key: 'voice',
      text: EDITED,
    });
    expect(saved.form, 'the character name is never in a template').not.toHaveProperty('name');

    // Rename it through its ⋯ menu on the Mode step.
    await page.locator('.step-dot', { hasText: 'Mode' }).click();
    await picker.getByRole('button', { name: `More for ${NAME}`, exact: true }).click();
    await page.getByRole('menuitem', { name: 'Rename' }).click();
    const rename = page.getByRole('dialog', { name: 'Rename template' });
    await rename.getByLabel('TEMPLATE NAME').fill(RENAMED);
    await rename.getByRole('button', { name: 'Rename', exact: true }).click();
    await expect(rename).toHaveCount(0);
    await expect(picker.getByRole('button', { name: RENAMED, exact: true })).toBeVisible();
    await expect(picker.getByRole('button', { name: NAME, exact: true })).toHaveCount(0);
    const slugs = (await list()).map((t) => t.slug);
    expect(slugs).toContain(slugOf(RENAMED));
    expect(slugs).not.toContain(slugOf(NAME));

    // Delete it through the menu, after the confirm.
    await picker.getByRole('button', { name: `More for ${RENAMED}`, exact: true }).click();
    await page.getByRole('menuitem', { name: 'Delete' }).click();
    const confirm = page.getByRole('dialog', { name: 'Delete this template?' });
    await confirm.getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(confirm).toHaveCount(0);
    await expect(picker.getByRole('button', { name: RENAMED, exact: true })).toHaveCount(0);
    expect((await list()).some((t) => t.slug === slugOf(RENAMED))).toBe(false);
  } finally {
    const left = (await list()).filter((t) => t.slug === slugOf(NAME) || t.slug === slugOf(RENAMED));
    for (const t of left) {
      const gone = await page.request.delete(`/api/chargen/templates/${t.slug}`);
      expect(gone.ok(), `deleting the journey template ${t.slug}: ${gone.status()}`).toBe(true);
    }
  }
});

// Library card → Manage Chats → Start new chat → persona → a fresh chat,
// on a character made for this test (so Porch Tester's chats stay as the
// conversation journeys left them). Start new chat is offered even though
// this character has no saved chat yet.
test('Manage Chats on a library card starts a new chat through the persona step', async ({ page }) => {
  const name = `Manage Chats ${test.info().project.name}`;
  const created = await page.request.post('/api/characters/create', {
    data: { name, firstMessage: '*The screen door creaks.* "Back again?"' },
  });
  expect(created.ok(), `create: ${created.status()}`).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  const sessions = async () =>
    (
      (await (
        await page.request.get(`/api/chat/sessions?characterId=${encodeURIComponent(id)}`)
      ).json()) as { sessions?: unknown[] }
    ).sessions ?? [];
  try {
    await openRoute(page, '/');
    const card = page.locator('.lib-card', { hasText: name });
    await card.getByRole('button', { name: 'More actions' }).click();
    await page.getByRole('menuitem', { name: 'Manage Chats' }).click();

    const manage = page.locator('.chat-history-modal');
    await expect(manage).toContainText('Manage Chats');
    await manage.getByRole('button', { name: '+ Start New Chat' }).click();
    await expect(manage).toHaveCount(0);

    const picker = page.locator('.modal', { hasText: `Start a new chat with ${name} as` });
    await expect(picker).toBeVisible();
    await picker.locator('.move-row').first().click();

    await expect(page).toHaveURL(/\/chat$/);
    await waitIdle(page);
    await expect(rows(page).filter({ hasText: 'Back again?' })).toHaveCount(1);
    await expect.poll(async () => (await sessions()).length).toBeGreaterThanOrEqual(1);
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
  }
});

// A card with its own system prompt asks, on a new chat, which prompt this
// chat sends (desktop new-chat picker parity); the answer can be changed
// later in the chat's settings drawer.
test('a new chat with a prompted card asks which system prompt it sends', { tag: SERIAL }, async ({ page }) => {
  const name = `Prompted ${test.info().project.name}`;
  const created = await page.request.post('/api/characters/create', {
    data: { name, firstMessage: 'Evening.', systemPrompt: 'JOURNEY_CARD_PROMPT for {{char}}' },
  });
  expect(created.ok(), `create: ${created.status()}`).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  const source = async () =>
    ((await (await page.request.get('/api/chat/state')).json()) as {
      promptSource?: { source?: string | null; amendments?: boolean | null; picker?: unknown };
    }).promptSource;
  try {
    await openRoute(page, '/');
    await page.locator('.lib-card', { hasText: name }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();

    const picker = page.getByRole('dialog', { name: 'Choose the system prompt for this chat' });
    await expect(picker).toBeVisible();
    await expect(picker).toContainText('JOURNEY_CARD_PROMPT');
    await picker.getByRole('radio', { name: /My prompt/ }).click();
    await expect(picker).toContainText('base: your prompt');
    await picker.getByRole('button', { name: 'Start chat' }).click();
    await expect(picker).toHaveCount(0);
    await expect.poll(async () => (await source())?.source).toBe('user');
    expect((await source())?.picker).toBeUndefined();

    await openChatSettings(page);
    const drawer = page.locator('.settings-drawer');
    await expect(drawer.getByRole('radio', { name: 'My prompt' })).toHaveAttribute('aria-checked', 'true');
    await drawer.getByRole('radio', { name: 'Card only' }).click();
    await expect.poll(async () => (await source())?.amendments).toBe(false);
    expect((await source())?.source).toBe('card');
    await expect(drawer.getByLabel('Append global prompt additions')).not.toBeChecked();
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
  }
});

test('the chat model sheet lists models you can tap, and offers providers', async ({ page }) => {
  await openPorchChat(page);
  await openModelSheet(page);
  const sheet = page.getByRole('dialog', { name: 'Change model' });
  const providerBar = sheet.getByRole('group', { name: 'Provider' });
  await expect(providerBar.getByRole('button', { name: 'Nano-GPT' })).toBeVisible();
  await expect(providerBar.getByRole('button', { name: 'xAI' })).toBeVisible();
  await sheet.locator('.model-picker-trigger').click();
  const option = sheet.locator('.mp-option').first();
  await expect(option).toBeVisible({ timeout: 30_000 });
  // A clipped dropdown still reports "visible"; hit-test the row instead.
  const hit = await option.evaluate((el) => {
    const r = el.getBoundingClientRect();
    const at = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
    return !!at && el.contains(at);
  });
  expect(hit).toBe(true);
  await sheet.locator('.model-picker-trigger').click();
  // The Realism evals lane rides the sheet (docs/design/one-chat-ux.md PR 6),
  // on phone too: same controls as the desktop dialog, in the same order.
  await expect(sheet.getByRole('heading', { name: 'Realism evals' })).toBeVisible();
  await expect(sheet.getByTestId('side-jobs-same-as-chat')).toBeVisible();
  await expect(sheet.getByTestId('side-jobs-host')).toHaveCount(0);
  await sheet.getByRole('button', { name: 'Close' }).click();
  await expect(sheet).toHaveCount(0);
});

test('a story opens in the studio: the sidebar switches screens, the Engine step offers Quick and Studio, and the reader can scroll', async ({ page }) => {
  // A fresh story each run: a draft resumes at the step it was left on, so a
  // story the other browser walked to Engine would not open on Idea below.
  const story = (await (await page.request.post('/api/stories', { data: { title: 'Journey Story' } })).json()) as { id: string; title: string };
  await openRoute(page, `/stories/${story.id}`);
  await expect(page.getByRole('heading', { name: 'Journey Story' })).toBeVisible();
  await page.getByTestId('studio-nav-director').click();
  await expect(page).toHaveURL(new RegExp(`/stories/${story.id}/director$`));
  await expect(page.getByTestId('director-directive')).toBeVisible();
  await page.getByTestId('studio-nav-lore').click();
  // exact: the "Lore & continuity" nav button also matches a loose name.
  await expect(page.getByRole('button', { name: 'Continuity', exact: true })).toBeVisible();
  await page.getByTestId('studio-nav-structure').click();
  await expect(page.getByTestId('story-continue')).toBeVisible();

  // Setup walks Idea → Cast → Shape → Engine. The idea comes first, so a story
  // that has none yet is given one before Next moves on.
  await openRoute(page, `/stories/${story.id}/setup`);
  await page.getByTestId('story-concept').fill('A lighthouse keeper finds a door in the rock.');
  for (let i = 0; i < 3; i++) await page.getByTestId('story-setup-next').click();
  await expect(page.getByTestId('story-engine-studio')).toBeVisible();
  await page.getByTestId('story-engine-quick').click();
  await expect(page.getByTestId('story-engine-quick')).toHaveClass(/\bon\b/);

  await openRoute(page, `/stories/${story.id}/read`);
  await page.getByTestId('reader-mode').getByRole('button', { name: 'Scroll' }).click();
  await expect(page.getByTestId('scroll-reader')).toBeVisible();
  await page.getByTestId('reader-mode').getByRole('button', { name: 'Book' }).click();
  await expect(page.getByTestId('scroll-reader')).toHaveCount(0);
});

test('New Story walks four steps, keeps the draft when you leave, and the shelf says where it stopped', async ({ page }) => {
  await openRoute(page, '/stories');
  await page.getByTestId('story-new').click();
  await expect(page).toHaveURL(/\/stories\/new$/);
  const step = page.getByTestId('story-setup-step');
  await expect(step).toHaveText('Idea');

  // No idea yet: Next asks for one instead of moving on (and saves nothing).
  await page.getByTestId('story-setup-next').click();
  await expect(page.getByText('Say what the story is first.')).toBeVisible();
  await expect(step).toHaveText('Idea');

  await page.getByTestId('story-title').fill('Draft Journey');
  await page.getByTestId('story-concept').fill('A courier on a drowned coast owes a smuggler forty silver.');
  await page.getByTestId('story-setup-next').click();
  await expect(step).toHaveText('Cast');
  await page.getByTestId('story-persona').click();
  await page.getByTestId('story-setup-next').click();
  await expect(step).toHaveText('Shape');
  await page.getByRole('button', { name: 'Fantasy', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Fantasy', exact: true })).toHaveClass(/\bon\b/);
  await page.getByTestId('story-setup-next').click();
  await expect(step).toHaveText('Engine');

  // Studio is the default and is recommended; Quick can be picked and shows its acts.
  await expect(page.getByTestId('story-engine-studio')).toHaveClass(/\bon\b/);
  await page.getByTestId('story-engine-quick').click();
  await expect(page.getByTestId('story-engine-quick')).toHaveClass(/\bon\b/);

  // Each job's model opens the picker, which offers the chat model and another host.
  await page.getByTestId('story-lane-prose').click();
  const sheet = page.getByTestId('story-model-picker');
  await expect(sheet).toContainText('Prose model');
  await expect(sheet.getByTestId('story-lane-chat')).toContainText('Same as chat');
  await sheet.getByTestId('story-lane-host').click();
  await expect(sheet.getByTestId('story-host-openRouter')).toBeVisible();
  await expect(sheet.getByTestId('story-lane-use')).toBeDisabled();
  await sheet.getByRole('button', { name: 'Close' }).click();
  await expect(sheet).toHaveCount(0);

  // Leaving keeps the draft; the shelf shows the step it stopped at.
  await page.getByRole('button', { name: 'Back to stories' }).click();
  await expect(page).toHaveURL(/\/stories$/);
  const book = page.locator('[data-testid^="story-book-"]', { hasText: 'Draft Journey' }).first();
  await expect(book).toContainText('Stopped at step 4 · Engine');
});

// Issue #348: two selected characters leave as one .porchpack, and the same
// file brought back is skipped by name, because the library still has them.
// Export opens each character's chats to pack them and then reopens the
// chat that was open, so the journeys after this one find it unchanged.
test('export two characters as one .porchpack; importing it back skips both by name', async ({ page }) => {
  await openRoute(page, '/');
  await page.getByTitle('Multi-select characters (for organizing, moving, etc.)').click();
  for (const name of ['Porch Tester', 'Second Guest']) {
    await page.locator('.lib-card', { hasText: name }).locator('.lib-open').click();
  }
  const bar = page.locator('.selection-bar');
  await expect(bar).toContainText('2 selected');

  const download = page.waitForEvent('download');
  await bar.getByRole('button', { name: '⬇ Export' }).click();
  const file = await download;
  expect(file.suggestedFilename()).toBe('Front Porch characters (2).porchpack');
  await expect(bar).toHaveCount(0);
  const notice = page.getByTestId('porch-notice');
  await expect(notice).toHaveText('Saved 2 characters to Front Porch characters (2).porchpack.');

  await page.getByTestId('porch-import-input').setInputFiles({
    name: file.suggestedFilename(),
    mimeType: 'application/octet-stream',
    buffer: await readFile((await file.path())!),
  });
  // A skip is news, not a failure: the notice, never the red error line.
  await expect(notice).toHaveText('Skipped 2 you already have: Porch Tester, Second Guest.');
  await expect(page.locator('p.error')).toHaveCount(0);
});

// Chat and the rest of the suite run on the stand-in backend. The Local model
// and preset cards are the local backend's (as on the desktop), so the host is
// switched to KoboldCpp for this journey only; nothing in it loads a model.
test.describe('the Local model card', () => {
  const setBackend = (page: Page, backend: 'kobold' | 'openRouter') =>
    page.request.post('/api/settings', { data: { backend } });

  // The stand-in backend as the suite set it up, put back in full: the host
  // restores each backend's last model on a switch, but naming it here
  // keeps the next spec independent of that.
  let standIn: { backend: string; remoteApiUrl: string; remoteModelName: string };
  test.beforeEach(async ({ request }) => {
    const s = await (await request.get('/api/settings')).json();
    standIn = { backend: s.backend, remoteApiUrl: s.remoteApiUrl, remoteModelName: s.remoteModelName };
  });

  // Whatever happened, the next spec finds the stand-in backend, working, and
  // no preset.
  test.afterEach(async ({ request }) => {
    const back = await request.post('/api/settings', { data: standIn });
    expect(back.ok(), `putting the stand-in backend back: ${back.status()}`).toBe(true);
    await request.post('/api/backend/local-model/preset', { data: { path: null } });
    const after = await (await request.get('/api/settings')).json();
    expect(after.remoteConfigured, 'the stand-in backend answers chat again').toBe(true);
  });

  test('is for a local backend only; there, a context and its verdict, then a KoboldCpp preset', async ({ page }) => {
    // The stand-in is a remote backend: no card, and no poll for one.
    const asked: string[] = [];
    page.on('request', (r) => asked.push(new URL(r.url()).pathname));
    await openRoute(page, '/models');
    await expect(page.getByRole('heading', { name: 'Models & backends' })).toBeVisible();
    await expect(page.getByTestId('local-model-card')).toHaveCount(0);
    await expect(page.getByTestId('kobold-preset-card')).toHaveCount(0);
    expect(asked).toContain('/api/backend/status');
    expect(asked).not.toContain('/api/backend/local-model');

    // The host switches to KoboldCpp (seeded by browser_test.dart with a local
    // model and one preset): the cards are there.
    const switched = await setBackend(page, 'kobold');
    expect(switched.ok(), `POST /api/settings backend=kobold: ${switched.status()}`).toBe(true);
    await openRoute(page, '/models');
    const card = page.getByTestId('local-model-card');
    await expect(card).toContainText('Set up for this computer automatically.');
    const verdict = page.getByTestId('local-model-verdict');

    // The speed test, in auto mode. The host refuses it until the model runs
    // (_speedTestWhyNot, lib/services/llm_provider.speed_test.dart), and the
    // model seeded here is only a header (e2e_local_model.dart): the button
    // is there, greyed, with the host's reason under it.
    const speedTest = card.getByTestId('speed-test-button');
    await expect(speedTest).toHaveText('Find the fastest settings for this computer');
    await expect(speedTest).toBeDisabled();
    await expect(card.getByTestId('speed-test-unavailable')).toHaveText('Start the model first, then run the test.');

    // Nothing below 16,384 is offered (the app never suggests less). A smaller
    // size set some other way is still shown as the one in use, and warned
    // about; 16,384 then puts it back.
    await expect(card.getByRole('button', { name: '16,384', exact: true })).toBeVisible();
    await expect(card.getByRole('button', { name: '8,192', exact: true })).toHaveCount(0);
    const small = await page.request.post('/api/backend/local-model/context', { data: { context: 8192 } });
    expect(small.ok(), `POST /api/backend/local-model/context 8192: ${small.status()}`).toBe(true);
    await openRoute(page, '/models');
    await expect(card.getByRole('button', { name: '8,192', exact: true })).toBeVisible();
    await expect(verdict).toContainText('Not recommended or supported.');
    await card.getByRole('button', { name: '16,384', exact: true }).click();
    await expect(verdict).toContainText('Works like now.');

    const presets = page.getByLabel('Chat uses');
    await presets.selectOption({ label: 'Long chats — 32k chat · fitted to the card · smart cache off' });
    await expect(card).toContainText('Uses your preset “Long chats”.');
    await expect(page.getByTestId('kobold-preset-card')).toContainText('lets KoboldCpp fit it to your card');
    // A preset runs its own settings: no speed test under it.
    await expect(speedTest).toHaveCount(0);

    // The preset sets the context: Settings locks the slider, in the desktop's
    // words, and the host refuses another one however it is asked.
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'generation');
    const slider = page.locator('.slider-field', { hasText: 'Context size' });
    await expect(slider.locator('input[type="range"]')).toBeDisabled();
    await expect(
      page.getByText('Context size is controlled by the active .kcpps preset and cannot be edited here.'),
    ).toBeVisible();
    const refused = await page.request.post('/api/settings', { data: { contextSize: 8192 } });
    expect(refused.status()).toBe(400);

    // Back to automatic, as it was, and the speed test with it.
    await openRoute(page, '/models');
    await presets.selectOption({ label: "The app's own settings (automatic)" });
    await expect(card).toContainText('Set up for this computer automatically.');
    await expect(speedTest).toBeDisabled();
  });

  // The host seeds "Risky" (browser_test.dart) beside "Long chats": a list of
  // programs to run and a public tunnel. The host will not start KoboldCpp
  // from a preset like that, so the pick is refused with the reason, which
  // the phone says beside the picker. Whatever happens, afterEach puts the
  // host back on no preset.
  test('a preset that would run a program is refused beside the picker, and is not turned on', async ({
    page,
    allowHttp,
  }) => {
    // The refused pick is the host's answer (422), not a fault.
    allowHttp((url, status) => status === 422 && /\/api\/backend\/local-model\/preset$/.test(url));
    const switched = await setBackend(page, 'kobold');
    expect(switched.ok(), `POST /api/settings backend=kobold: ${switched.status()}`).toBe(true);
    await openRoute(page, '/models');
    const card = page.getByTestId('local-model-card');
    await expect(card).toContainText('Set up for this computer automatically.');

    const listed = (await (await page.request.get('/api/backend/local-model')).json()) as {
      presets: { path: string; name: string }[];
    };
    const risky = listed.presets.find((p) => p.name === 'Risky');
    expect(risky, 'the host seeded a Risky preset in the engine folder').toBeTruthy();

    const picker = page.getByLabel('Chat uses');
    await picker.selectOption(risky!.path);
    const refused = page.getByTestId('kobold-preset-card').getByTestId('preset-refused');
    await expect(refused).toBeVisible();
    await expect(refused).toContainText('mcpfile');
    await expect(refused).toContainText('remotetunnel');
    await expect(refused).toContainText('pick another preset');

    // Not turned on: the picker is where it was, the card still says
    // automatic, and the host has no preset.
    await expect(picker).toHaveValue('');
    await expect(card).toContainText('Set up for this computer automatically.');
    await expect(card).not.toContainText('Uses your preset');
    const after = (await (await page.request.get('/api/backend/local-model')).json()) as { preset: unknown };
    expect(after.preset, 'the host did not turn it on').toBeNull();

    // The host says no to whoever asks, not only to this page.
    const direct = await page.request.post('/api/backend/local-model/preset', { data: { path: risky!.path } });
    expect(direct.status()).toBe(422);
    expect(((await direct.json()) as { error: string }).error).toContain('mcpfile');

    // A preset that is fine is picked as before, and the reason goes.
    await picker.selectOption({ label: 'Long chats — 32k chat · fitted to the card · smart cache off' });
    await expect(card).toContainText('Uses your preset “Long chats”.');
    await expect(refused).toHaveCount(0);
  });
});

test.describe.serial('Director Mode', { tag: SERIAL }, () => {
  // Stepping out turns the 1:1 into a group card in the shared library, and
  // the other project's specs then find two cards named Second Guest or Porch
  // Tester. Whatever happened, the group this spec made goes again.
  let groupsBefore: string[] = [];
  const groupIds = async (request: APIRequestContext) =>
    ((await (await request.get('/api/groups')).json()) as { groups: { id: string }[] }).groups.map((g) => g.id);
  test.beforeEach(async ({ request }) => {
    groupsBefore = await groupIds(request);
  });
  test.afterEach(async ({ request }) => {
    for (const id of await groupIds(request)) {
      if (groupsBefore.includes(id)) continue;
      const gone = await request.post(`/api/groups/${id}/delete`);
      expect(gone.ok(), `removing the group this spec made: ${gone.status()}`).toBe(true);
    }
  });

  test('step out of a scene to direct it, undo, direct a note, and step back in', async ({ page }) => {
    // Second Guest's own chat, so the conversion leaves Porch Tester's alone.
    await openRoute(page, '/');
    await page.locator('.lib-card:not(.group-card)', { hasText: 'Second Guest' }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);

    const box = page.locator('textarea.composer-input');
    const strip = page.locator('.director-strip');
    // The strip's own button is disabled while the join's turn settles, and
    // Playwright waits for that before clicking.
    const stepOut = async () => {
      await strip.getByRole('button', { name: 'Step out to direct' }).click();
      await waitIdle(page);
    };
    await sendLine(page, '/join Porch Tester');
    // The join settles after the send returns; stepping out before it lands
    // is refused as a busy turn. The cast banner lives in the sidebar, so
    // below 1024 the drawer is opened to read it (PR 1b).
    await openSidebar(page);
    await expect(page.getByText('Porch Tester joined the scene')).toBeVisible();
    await waitIdle(page);
    await openDirectorCard(page);
    await expect(strip).toContainText('You’re in the scene');

    // Stepping out turns the 1:1 with a guest into a group, then directs it.
    await stepOut();
    await expect(strip).toContainText('You’re directing');
    await expect(box).toHaveAttribute('placeholder', 'Direct the scene…');
    // Below 1024 the Director lives in the drawer; step back to the chat.
    await closeSidebar(page);
    const undo = page.locator('.undo-bar');
    await expect(undo).toContainText('You stepped out to direct');
    const before = await rows(page).count();
    await undo.getByRole('button', { name: 'Undo' }).click();
    await expect(strip).toContainText('You’re in the scene');
    await expect(rows(page)).toHaveCount(before - 1); // the goodbye is gone

    await openDirectorCard(page);
    await stepOut();
    await expect(undo).toContainText('You stepped out to direct'); // offered again
    // The auto-chat delay saves on the host when the slider is let go.
    const delay = strip.getByLabel('Auto-chat delay in seconds');
    const savedDelay = await delay.inputValue();
    await delay.fill('4.5');
    await delay.blur();
    await expect
      .poll(async () => {
        const s = (await (await page.request.get('/api/chat/state')).json()) as {
          director?: { delaySeconds?: number | null };
        };
        return s.director?.delaySeconds;
      })
      .toBe(4.5);
    await page.request.post('/api/chat/director/delay', { data: { seconds: Number(savedDelay) } });
    await closeSidebar(page);
    await sendLine(page, 'The porch light flickers out.');
    await waitIdle(page);
    const note = page.locator('.bubble.director-note', { hasText: 'The porch light flickers out.' });
    await expect(note).toContainText('Director');
    await expect(lastRow(page).locator('.bubble.ai')).toContainText(REPLY);

    await openDirectorCard(page);
    await strip.getByRole('button', { name: 'Step back in' }).click();
    await waitIdle(page);
    await expect(strip).toContainText('You’re in the scene');
    await expect(box).toHaveAttribute('placeholder', 'Message…');
  });

  test('pin a scene goal, set the auto-chat run, cue a speaker and narrate', async ({ page }) => {
    await openRoute(page, '/');
    await page.locator('.lib-card:not(.group-card)', { hasText: 'Second Guest' }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);

    const strip = page.locator('.director-strip');
    // The strip's own button is disabled while the join's turn settles, and
    // Playwright waits for that before clicking.
    const stepOut = async () => {
      await strip.getByRole('button', { name: 'Step out to direct' }).click();
      await waitIdle(page);
    };
    await sendLine(page, '/join Porch Tester');
    // The cast banner lives in the sidebar; below 1024 it is in the drawer.
    await openSidebar(page);
    await expect(page.getByText('Porch Tester joined the scene')).toBeVisible();
    await waitIdle(page);
    await openDirectorCard(page);
    await stepOut();
    await expect(strip).toContainText('You’re directing');

    const directorState = async () =>
      ((await (await page.request.get('/api/chat/state')).json()) as {
        director?: { goal?: string; turnBudget?: number };
      }).director;

    await strip.getByLabel('Scene goal').fill('Find the lost key before dawn');
    await strip.getByRole('button', { name: 'Pin' }).click();
    await expect(strip.getByRole('note')).toContainText('Find the lost key before dawn');
    await expect.poll(async () => (await directorState())?.goal).toBe('Find the lost key before dawn');

    const run = strip.getByLabel('Auto-chat run length');
    const savedRun = await run.inputValue();
    await run.selectOption('6');
    await expect.poll(async () => (await directorState())?.turnBudget).toBe(6);
    await page.request.post('/api/chat/director/budget', { data: { turns: Number(savedRun) } });

    // A cue no longer fires the member: it holds them for the next send,
    // the same slot the cast chip's Next pill uses. The chip fills, the
    // row says who is held, and the held member answers the next line.
    await strip.getByLabel('Cue who speaks next').getByRole('button', { name: 'Porch Tester' }).click();
    await expect(strip.getByRole('button', { name: '✓ Porch Tester' })).toBeVisible();
    await expect(strip.getByLabel(/Cue who speaks next — Porch Tester is held/)).toBeVisible();
    let before = await rows(page).count();
    await sendLine(page, 'What do we do now?');
    await waitIdle(page);
    await expect(rows(page)).toHaveCount(before + 2);
    await expect(lastRow(page).locator('.msg-speaker')).toContainText('Porch Tester');
    await expect(lastRow(page).locator('.bubble.ai')).toContainText(REPLY);

    // A quick beat is a director's note the cast answers.
    before = await rows(page).count();
    await strip.getByRole('button', { name: /Raise the stakes/ }).click();
    await waitIdle(page);
    await expect(rows(page)).toHaveCount(before + 2);
    await expect(page.locator('.bubble.director-note').last()).toContainText('Director');
    // The waitIdle above can pass before the server starts the cast's answer;
    // a line sent while that answer streams stays in the box by design.
    await waitIdle(page);

    // A whisper pins for one member and clears from the strip.
    await sendLine(page, '/whisper Porch Tester You hid the key.');
    const whisper = strip.getByRole('note').filter({ hasText: 'Porch Tester: You hid the key.' });
    await expect(whisper).toBeVisible();
    // The command's banner line comes a refresh after the pinned note. On a
    // phone it replaces a two-line banner above the strip, so the ✕ moves up
    // under a tap that lands then. Wait for it before tapping.
    await expect(page.locator('.cast-banner')).toHaveText('Only Porch Tester knows this now.');
    await strip.getByRole('button', { name: 'Clear the whisper to Porch Tester' }).click();
    await expect(whisper).toHaveCount(0);

    // The narrator's beat lands as its own line, and the cast answers it.
    before = await rows(page).count();
    await sendLine(page, '/narrate a storm rolls in');
    await waitIdle(page);
    await expect(page.locator('.bubble.director-note', { hasText: 'Narrator' })).toBeVisible();
    await expect(rows(page)).toHaveCount(before + 2);

    await strip.getByRole('button', { name: 'Clear the scene goal' }).click();
    await expect.poll(async () => (await directorState())?.goal).toBe('');
  });

  test('auto-chat pauses with its turns kept, resumes, and stops', async ({ page }) => {
    await openRoute(page, '/');
    await page.locator('.lib-card:not(.group-card)', { hasText: 'Second Guest' }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);

    const strip = page.locator('.director-strip');
    // The strip's own button is disabled while the join's turn settles, and
    // Playwright waits for that before clicking.
    const stepOut = async () => {
      await strip.getByRole('button', { name: 'Step out to direct' }).click();
      await waitIdle(page);
    };
    await sendLine(page, '/join Porch Tester');
    // The cast banner lives in the sidebar; below 1024 it is in the drawer.
    await openSidebar(page);
    await expect(page.getByText('Porch Tester joined the scene')).toBeVisible();
    await waitIdle(page);
    await openDirectorCard(page);
    await stepOut();
    await expect(strip).toContainText('You’re directing');

    type Director = { delaySeconds?: number | null; turnBudget?: number; turnsLeft?: number | null };
    const director = async () =>
      ((await (await page.request.get('/api/chat/state')).json()) as { director?: Director }).director;
    const saved = await director();
    // A long wait between turns, so the run sits still after each one.
    await page.request.post('/api/chat/director/delay', { data: { seconds: 60 } });
    await page.request.post('/api/chat/director/budget', { data: { turns: 3 } });
    try {
      let before = await rows(page).count();
      await strip.getByRole('button', { name: '▶ Auto-chat', exact: true }).click();
      await expect(rows(page)).toHaveCount(before + 1);
      await expect.poll(async () => (await director())?.turnsLeft).toBe(2);

      await strip.getByRole('button', { name: /Pause auto-chat/ }).click();
      const resume = strip.getByRole('button', { name: /Resume auto-chat \(2 left\)/ });
      await expect(resume).toBeVisible();

      before = await rows(page).count();
      await resume.click();
      await expect(rows(page)).toHaveCount(before + 1);
      await expect.poll(async () => (await director())?.turnsLeft).toBe(1);

      await strip.getByRole('button', { name: /Stop auto-chat/ }).click();
      await expect(strip.getByRole('button', { name: '▶ Auto-chat', exact: true })).toBeVisible();
      await expect.poll(async () => (await director())?.turnsLeft ?? null).toBeNull();
    } finally {
      await page.request.post('/api/chat/director/autoplay', { data: { on: false } });
      await page.request.post('/api/chat/director/delay', {
        data: { seconds: saved?.delaySeconds ?? 15 },
      });
      await page.request.post('/api/chat/director/budget', { data: { turns: saved?.turnBudget ?? 0 } });
    }
  });
});

// The real sandboxed app and real host-owned preset seeded by browser_test.dart.
test('upload and clear a preset chat template without changing the model settings', async ({ page }) => {
  const settings = await (await page.request.get('/api/settings')).json();
  try {
    const switched = await page.request.post('/api/settings', { data: { backend: 'kobold' } });
    expect(switched.ok()).toBe(true);
    await page.goto('/#/models');
    const select = page.locator('#kc-preset');
    await expect(select).toBeVisible();
    const model = await (await page.request.get('/api/backend/local-model')).json();
    const preset = model.presets.find((entry: { name: string }) => entry.name === 'Long chats');
    expect(preset).toBeTruthy();
    await select.selectOption(preset.path);
    const panel = page.getByRole('heading', { name: 'Chat template', exact: true }).locator('..');
    await expect(panel.getByText('Upload .jinja file')).toBeVisible();
    await panel.screenshot({ path: test.info().outputPath('template-before.png') });
    const upload = page.waitForResponse(response =>
      response.url().endsWith('/api/backend/local-model/chat-template') && response.request().method() === 'POST');
    await panel.locator('input[type=file]').setInputFiles({
      name: 'example-chat-template.jinja', mimeType: 'text/plain',
      buffer: Buffer.from('{% if enable_thinking is false %}direct{% endif %}'),
    });
    const response = await upload;
    expect(response.ok(), await response.text()).toBe(true);
    const saved = await response.json();
    expect(saved.preset.path).toBe(preset.path);
    expect(saved.preset.chatTemplate).toMatch(/chat_templates[/\\][a-f0-9]+[/\\]example-chat-template\.jinja$/);
    await expect(panel.getByRole('button', { name: 'Use embedded template' })).toBeVisible();
    await expect(panel.getByRole('status')).toContainText('Restart KoboldCpp');
    await panel.screenshot({ path: test.info().outputPath('template-after.png') });
    await page.reload();
    await expect(panel.getByRole('button', { name: 'Use embedded template' })).toBeVisible();
    const clearing = page.waitForResponse(response =>
      response.url().endsWith('/api/backend/local-model/chat-template') && response.request().method() === 'POST');
    await panel.getByRole('button', { name: 'Use embedded template' }).click();
    expect((await clearing).ok()).toBe(true);
    await expect(panel.getByText('Uses the template embedded in the GGUF.')).toBeVisible();
    const after = await (await page.request.get('/api/backend/local-model')).json();
    expect(after.model).toBe(model.model);
    expect(after.preset.chatTemplate).toBe('');
  } finally {
    await page.request.post('/api/backend/local-model/preset', { data: { path: null } });
    await page.request.post('/api/settings', { data: {
      backend: settings.backend, remoteApiUrl: settings.remoteApiUrl, remoteModelName: settings.remoteModelName,
    } });
  }
});


test('expression intensity rerolls Strong and can follow the pack again', async ({page, allowHttp}) => {
  await page.request.post('/api/image/expression-pack/discard');
  allowHttp((url,status) => status === 404 && url.includes('/api/image/expression-pack/source'));
  const saved=await (await page.request.get('/api/image/config')).json() as {backend:string;localUrl:string};
  try {
    expect((await page.request.post('/api/image/config',{data:{backend:'a1111',localUrl:'http://127.0.0.1:9',currentPassword:process.env.FPAI_PASSWORD}})).ok()).toBe(true);
    await openRoute(page,'/images');
    await page.getByRole('tab',{name:'Expression pack',exact:true}).click();
    const panel=page.locator('#studio-pack-panel');
    await panel.getByLabel('Character',{exact:true}).selectOption({label:'Porch Tester'});
    await panel.getByLabel('Image prompt',{exact:true}).fill('portrait');
    await panel.getByLabel('Pack picture file').setInputFiles({name:'synthetic.png',mimeType:'image/png',buffer:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAEAAAABQCAIAAAAm3eQSAAAAkUlEQVR4nO3PUQkAIBTAQGOb5CUxoCH8OITBAtzWnvN1iwsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKCB8YiXgQvuWSoOwHWgQgAAAABJRU5ErkJggg==','base64')});
    const intensity=panel.getByLabel('Expression intensity',{exact:true});
    await intensity.selectOption('subtle');
    await panel.getByRole('button',{name:'Prompt rules...',exact:true}).click();
    await expect(page.getByRole('dialog')).toContainText('gently tightened lips');
    await page.getByRole('dialog').getByRole('button',{name:'Cancel',exact:true}).click();
    await intensity.selectOption('strong');
    await panel.getByRole('button',{name:'Prompt rules...',exact:true}).click();
    await expect(page.getByRole('dialog')).toContainText('deeply furrowed brows');
    await page.getByRole('dialog').getByRole('button',{name:'Cancel',exact:true}).click();
    await intensity.selectOption('subtle');
    // An unavailable real backend exercises failed-slot iteration without a fake image server.
    await panel.getByRole('button',{name:'Start pack',exact:true}).click();
    await expect(panel.getByLabel('Pack expression intensity')).toBeEnabled({timeout:60_000});
    await panel.getByText('Tune anger',{exact:true}).click();
    const slot=panel.getByLabel('Intensity for anger');
    await expect(slot).toHaveValue('pack');
    await slot.selectOption('strong');
    await expect(panel.getByLabel('Prompt for anger')).toHaveValue(/deeply furrowed brows/);
    const retry=panel.getByRole('button',{name:'Retry anger with these settings',exact:true});
    await retry.click();
    await expect(slot).toBeEnabled({timeout:60_000});
    await expect(slot).toHaveValue('strong');
    await panel.getByText('Tune anger',{exact:true}).click();
    await slot.selectOption('pack');
    await expect(panel.getByLabel('Prompt for anger')).toHaveValue(/gently tightened lips/);
    await panel.getByLabel('Prompt for anger').fill('my exact expression');
    await retry.click();
    await expect(slot).toBeEnabled({timeout:60_000});
    await expect(slot).toHaveValue('pack');
    await expect(panel.getByLabel('Prompt for anger')).toHaveValue('my exact expression');
    await expect(panel).toContainText('A custom prompt overrides intensity');
  } finally {
    await page.request.post('/api/image/expression-pack/discard');
    await page.request.post('/api/image/config',{data:{backend:saved.backend,localUrl:saved.localUrl,currentPassword:process.env.FPAI_PASSWORD}});
  }
});

test('image batches prepare full expressions with rules and persist across navigation', async ({page}) => {
  const original=await (await page.request.get('/api/image/config')).json() as {backend:string;localUrl:string;model:string};
  let created: string[]=[];
  try {
    expect((await page.request.post('/api/image/config',{data:{backend:'a1111',model:'synthetic-checkpoint',localUrl:'http://127.0.0.1:9',currentPassword:process.env.FPAI_PASSWORD}})).ok()).toBe(true);
    await openRoute(page,'/images');
    await expect(page.getByRole('heading',{name:'Image Studio',exact:true})).toBeVisible();
    await page.getByRole('tab',{name:'Batch',exact:true}).click();
    await page.getByLabel('Find characters').fill('Porch Tester');
    await page.getByRole('button',{name:'Select visible',exact:true}).click();
    await page.getByLabel('Save destination',{exact:true}).selectOption('expressions');
    await page.getByLabel('Expression set',{exact:true}).selectOption('full');
    await page.getByRole('button',{name:'Prompt rules · global defaults',exact:true}).click();
    const dialog=page.getByRole('dialog',{name:'Prompt rules'});
    await dialog.getByLabel('Prefix',{exact:true}).fill('Preserve the costume.');
    await dialog.getByRole('button',{name:'Use for this pack',exact:true}).click();
    await page.getByRole('button',{name:'Prepare for 1 character',exact:true}).click();
    await expect(page.getByRole('button',{name:'Start 28 images',exact:true})).toBeVisible();
    const queue=await (await page.request.get('/api/image/batches')).json() as {jobs:{id:string;prompt:string;kind:string;state:string}[]};
    created=queue.jobs.filter(j=>j.state==='waiting').map(j=>j.id);
    expect(created).toHaveLength(28);
    expect(queue.jobs.filter(j=>created.includes(j.id)).every(j=>j.prompt.startsWith('Preserve the costume.') && j.kind==='expressions')).toBe(true);
    await openRoute(page,'/models'); await openRoute(page,'/images');
    await page.getByRole('tab',{name:'Batch',exact:true}).click();
    await page.getByRole('button',{name:'Queue',exact:true}).click();
    await expect(page.getByRole('button',{name:'Start 28 images',exact:true})).toBeVisible();
    await page.reload(); await page.getByRole('tab',{name:'Batch',exact:true}).click();
    await page.getByRole('button',{name:'Queue',exact:true}).click();
    await expect(page.getByRole('button',{name:'Start 28 images',exact:true})).toBeVisible();
  } finally {
    for (const id of created) await page.request.post(`/api/image/batches/${id}/review`,{data:{action:'discard'}});
    await page.request.post('/api/image/config',{data:{backend:original.backend,model:original.model,localUrl:original.localUrl,currentPassword:process.env.FPAI_PASSWORD}});
  }
});


test('evaluation view is remembered and synchronized between chat clients', async ({ page }) => {
  const original = await (await page.request.get('/api/settings')).json() as { evaluationMinimized?: boolean };
  let objectiveId = '';
  const other = await page.context().newPage();
  const objective = async (data: Record<string, unknown>) => {
    const response = await page.request.post('/api/chat/tools/objective', { data });
    expect(response.ok()).toBe(true);
    return response.json();
  };
  try {
    expect((await page.request.post('/api/settings', { data: { evaluationMinimized: false } })).ok()).toBe(true);
    await openPorchChat(page);
    const created = await objective({ action: 'set', goal: 'Review the synthetic progress display' }) as { objectives: { primary: { id: string } } };
    objectiveId = created.objectives.primary.id;
    expect((await page.request.post('/api/chat/tools/task', { data: { action: 'add', id: objectiveId, description: 'Inspect the evaluation panel' } })).ok()).toBe(true);
    await openRoute(other, '/chat');
    await expect(other.locator('.chat-view')).toBeVisible();
    await objective({ action: 'check' });
    await page.getByRole('button', { name: 'Minimize evaluation', exact: true }).click();
    await expect(other.getByRole('button', { name: 'Show evaluation details', exact: true })).toBeVisible();
    await other.getByRole('button', { name: 'Show evaluation details', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Minimize evaluation', exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Minimize evaluation', exact: true }).click();
    await expect.poll(async () => (await (await page.request.get('/api/settings')).json() as { evaluationMinimized: boolean }).evaluationMinimized).toBe(true);
    await page.getByRole('button', { name: 'Skip goal check', exact: true }).click();
    await expect(page.locator('.proc-overlay')).toHaveCount(0);
    await page.reload();
    await expect(page.locator('.chat-view')).toBeVisible();
    await objective({ action: 'check' });
    await expect(page.getByRole('button', { name: 'Show evaluation details', exact: true })).toBeVisible();
    await expect(page.locator('.proc-stages')).toHaveCount(0);
    await page.getByRole('button', { name: 'Skip goal check', exact: true }).click();
    await expect(page.locator('.proc-overlay')).toHaveCount(0);
  } finally {
    await page.request.post('/api/chat/skip-objective-check');
    if (objectiveId) await objective({ action: 'clear', id: objectiveId });
    expect((await page.request.post('/api/settings', { data: { evaluationMinimized: original.evaluationMinimized === true } })).ok()).toBe(true);
    await other.close();
  }
});

// A greeting reaches the bubble with {{char}} and {{user}} filled in
// (CLAUDE.md, "Definition of done": rendered text never shows them).
test('a fresh chat shows the greeting with names, not placeholders', { tag: SERIAL }, async ({ page }) => {
  const name = `Greeter ${test.info().project.name}`;
  const created = await page.request.post('/api/characters/create', {
    data: { name, firstMessage: 'Evening, {{user}}. {{char}} saved you a chair.' },
  });
  expect(created.ok(), `create: ${created.status()}`).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  try {
    await openRoute(page, '/');
    await page.locator('.lib-card', { hasText: name }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    const greeting = rows(page).first().locator('.bubble.ai');
    await expect(greeting).toContainText(`${name} saved you a chair.`);
    await expect(greeting).not.toContainText('{{');
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
  }
});

// The web follows the desktop's theme: flipping the desktop's Dark Mode
// from here repaints this page with the palette the desktop resolved, a
// reload keeps it before the socket speaks, and "On this device" can keep a
// different mode here without touching the desktop.
test('the theme follows the desktop, and a device can keep its own mode', { tag: SERIAL }, async ({ page }) => {
  const bg = () =>
    page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--bg').trim());
  const mode = () => page.evaluate(() => document.documentElement.dataset.theme);
  await openRoute(page, '/settings');
  await openSettingsTab(page, 'appearance');
  const dark = page.getByLabel('Dark mode');
  await expect(dark).toBeEnabled();
  const was = await dark.isChecked();
  try {
    await dark.setChecked(false);
    await expect.poll(mode).toBe('light');
    await expect.poll(bg).toBe('#f8f4ed');
    await page.reload();
    // A reload reopens Settings on its first tab, as the desktop does; the
    // device controls live under Appearance, so open it again.
    await openSettingsTab(page, 'appearance');
    await expect.poll(mode).toBe('light');
    await expect(page.getByLabel('Dark mode')).not.toBeChecked();

    await page.getByLabel('Theme on this device').selectOption('dark');
    await expect.poll(mode).toBe('dark');
    await expect.poll(bg).toBe('#1b1611');
    const s = (await (await page.request.get('/api/settings')).json()) as { theme?: { mode?: string } };
    expect(s.theme?.mode, 'the device choice must not change the desktop').toBe('light');
  } finally {
    await page.getByLabel('Theme on this device').selectOption('desktop');
    const back = await page.request.post('/api/settings', { data: { darkMode: was } });
    expect(back.ok(), `restoring Dark Mode: ${back.status()}`).toBe(true);
  }
});

// The Appearance tab is host-wide (PR 7b): a gallery card, an accent swatch,
// the corner scale and the UI font set here are the desktop's settings, the
// page repaints at once, and a reload reads them back.
test('the theme gallery, accent, corners and font set on the web are the desktop settings', { tag: SERIAL }, async ({ page }) => {
  type Appearance = { themeId?: string; accent?: string | null; corners?: string; uiFont?: string };
  const read = async () =>
    ((await (await page.request.get('/api/settings')).json()) as { appearance?: Appearance }).appearance ?? {};
  const radiusScale = () =>
    page.evaluate(() => document.documentElement.style.getPropertyValue('--radius-scale'));
  const uiFont = () =>
    page.evaluate(() => document.documentElement.style.getPropertyValue('--ui-font'));
  const was = await read();
  await openRoute(page, '/settings');
  await openSettingsTab(page, 'appearance');
  try {
    await page.getByRole('radio', { name: 'Harbor theme' }).click();
    await expect.poll(async () => (await read()).themeId).toBe('harbor');

    await page.getByRole('radio', { name: /^Accent #/ }).first().click();
    await expect.poll(async () => (await read()).accent).not.toBeNull();

    await page.getByRole('radio', { name: 'Sharp' }).click();
    await expect.poll(async () => (await read()).corners).toBe('sharp');
    await expect.poll(radiusScale).toBe('0.25');

    await page.getByRole('radio', { name: 'Atkinson' }).click();
    await expect.poll(async () => (await read()).uiFont).toBe('atkinson');
    await expect.poll(uiFont).toContain('Atkinson');

    await page.reload();
    await openSettingsTab(page, 'appearance');
    await expect(page.getByRole('radio', { name: 'Harbor theme' })).toHaveAttribute('aria-checked', 'true');
    await expect.poll(radiusScale).toBe('0.25');
    await expect.poll(uiFont).toContain('Atkinson');
  } finally {
    const back = await page.request.post('/api/settings', {
      data: {
        themeId: was.themeId ?? 'porch',
        accent: was.accent ?? '',
        corners: was.corners ?? 'default',
        uiFont: was.uiFont ?? 'inter',
      },
    });
    expect(back.ok(), `restoring the appearance: ${back.status()}`).toBe(true);
  }
});

// Bubble Opacity is the desktop's own setting: the phone's slider writes it,
// this page's bubbles fade at once, and a reload reads the stored value back.
test('bubble opacity set on the phone is the desktop setting and survives a reload', { tag: SERIAL }, async ({ page }) => {
  const read = async () =>
    ((await (await page.request.get('/api/settings')).json()) as { bubbleOpacity?: number }).bubbleOpacity;
  const alpha = () =>
    page.evaluate(() => document.documentElement.style.getPropertyValue('--chat-bubble-alpha'));
  const was = (await read()) ?? 1;
  const target = Math.abs(was - 0.45) < 0.01 ? 0.55 : 0.45;
  await openRoute(page, '/settings');
  await openSettingsTab(page, 'appearance');
  const slider = page.getByLabel('Bubble Opacity', { exact: true });
  await expect(slider).toBeEnabled();
  try {
    await slider.fill(String(target));
    await expect.poll(alpha).toBe(String(target));
    await expect.poll(read, { message: 'the posted opacity round-trips' }).toBe(target);
    await page.reload();
    // Reload reopens Settings on General (the desktop's first tab); the
    // slider lives under Appearance.
    await openSettingsTab(page, 'appearance');
    await expect(page.getByLabel('Bubble Opacity', { exact: true })).toBeEnabled();
    expect(Number(await page.getByLabel('Bubble Opacity', { exact: true }).inputValue())).toBeCloseTo(target, 5);
    await expect.poll(alpha).toBe(String(target));
  } finally {
    const back = await page.request.post('/api/settings', { data: { bubbleOpacity: was } });
    expect(back.ok(), `restoring Bubble Opacity: ${back.status()}`).toBe(true);
  }
});

// Settings → Voice & Media (PR 7c): the expression controls, the Image
// Generation switch and Auto-send transcription are the desktop's own host
// settings — each change lands on the host, and a reload reads it back.
test('Voice & Media set on the web are the desktop settings and survive a reload', { tag: SERIAL }, async ({ page }) => {
  type Voice = {
    sttEnabled?: boolean;
    autoSendTranscription?: boolean;
    imageGenEnabled?: boolean;
    expressionEnabled?: boolean;
    expressionMode?: string;
    expressionEmojiBurst?: boolean;
    expressionEmojiBurstSize?: number;
  };
  const read = async () => (await (await page.request.get('/api/voice/status')).json()) as Voice;
  const was = await read();
  const box = (name: string) => page.getByRole('checkbox', { name, exact: true });
  const mode = was.expressionMode === 'manual' ? 'llm' : 'manual';
  const size = was.expressionEmojiBurstSize === 44 ? 52 : 44;
  await openRoute(page, '/settings');
  await openSettingsTab(page, 'voice-media');
  try {
    // The sub-controls show only while their switch is on, as on the desktop.
    await box('Expression Images').setChecked(true);
    await expect.poll(async () => (await read()).expressionEnabled).toBe(true);
    await page.getByLabel('Classification', { exact: true }).selectOption(mode);
    await expect.poll(async () => (await read()).expressionMode).toBe(mode);
    await box('Expression Emoji Burst').setChecked(true);
    await expect.poll(async () => (await read()).expressionEmojiBurst).toBe(true);
    await page.getByLabel('Burst emoji size', { exact: true }).fill(String(size));
    await expect.poll(async () => (await read()).expressionEmojiBurstSize).toBe(size);

    await box('Image Generation').setChecked(!was.imageGenEnabled);
    await expect.poll(async () => (await read()).imageGenEnabled).toBe(!was.imageGenEnabled);

    await box('Enable Voice Input').setChecked(true);
    await expect.poll(async () => (await read()).sttEnabled).toBe(true);
    await box('Auto-send transcription').setChecked(!was.autoSendTranscription);
    await expect
      .poll(async () => (await read()).autoSendTranscription, { message: 'auto-send reached the host' })
      .toBe(!was.autoSendTranscription);

    await page.reload();
    await openSettingsTab(page, 'voice-media');
    await expect(page.getByLabel('Classification', { exact: true })).toHaveValue(mode);
    await expect(page.getByLabel('Burst emoji size', { exact: true })).toHaveValue(String(size));
    await expect(page.getByText(`${size} px`, { exact: true })).toBeVisible();
    await expect(box('Image Generation')).toBeChecked({ checked: !was.imageGenEnabled });
    await expect(box('Auto-send transcription')).toBeChecked({ checked: !was.autoSendTranscription });
  } finally {
    const back = await page.request.post('/api/voice/settings', {
      data: {
        sttEnabled: was.sttEnabled ?? false,
        autoSendTranscription: was.autoSendTranscription ?? false,
        imageGenEnabled: was.imageGenEnabled ?? true,
        expressionEnabled: was.expressionEnabled ?? false,
        expressionMode: was.expressionMode ?? 'llm',
        expressionEmojiBurst: was.expressionEmojiBurst ?? false,
        expressionEmojiBurstSize: was.expressionEmojiBurstSize ?? 28,
      },
    });
    expect(back.ok(), `restoring Voice & Media: ${back.status()}`).toBe(true);
  }
});

test(
  'locations on the phone: the library groups, the law speaks over the wire, delete takes the places with it',
  { tag: SERIAL },
  async ({ page, acceptConfirms }) => {
    // ── Seed through the relay (same POST the editor saves with) ─────────
    const list = async () =>
      ((await (await page.request.get('/api/worlds')).json()) as {
        worlds: { id?: string; name: string; parentWorldId?: string | null }[];
      }).worlds;
    for (const w of await list()) {
      if (w.name.startsWith('Journey '))
        await page.request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
    }
    const root = await page.request.post('/api/worlds', {
      data: {
        name: 'Journey Bletchport',
        description: 'Harbour lamps and salt wind.',
        climateEnabled: true,
        create: true,
      },
    });
    expect(root.ok(), 'create the root place').toBe(true);
    const rootId = (await list()).find((w) => w.name === 'Journey Bletchport')!.id!;
    const child = await page.request.post('/api/worlds', {
      data: {
        name: 'Journey Lighthouse',
        description: 'Warm lamplight over cold rope and tar.',
        climateEnabled: false,
        parentWorldId: rootId,
        create: true,
      },
    });
    expect(child.ok(), 'create the place inside it').toBe(true);

    // The law is server-side: an unknown parent answers 400 with its own
    // sentence — the phone cannot persist what the desktop would refuse.
    const bad = await page.request.post('/api/worlds', {
      data: { name: 'Journey Orphan', parentWorldId: 'no-such-world', create: true },
    });
    expect(bad.status()).toBe(400);
    expect(((await bad.json()) as { error: string }).error).toContain(
      'no longer exists',
    );

    // ── The library: the world gets a card, its place is a row ──────────
    await openRoute(page, '/worlds');
    const card = page
      .locator('.wsg-world-card')
      .filter({ hasText: 'Journey Bletchport' });
    await expect(card).toHaveCount(1);
    await expect(
      page.locator('.wsg-world-name', { hasText: /^Journey Lighthouse$/ }),
      'a place never gets a card of its own',
    ).toHaveCount(0);
    const toggle = card.locator('[data-testid="world-places-toggle"]');
    await expect(toggle).toContainText('1 place');
    await toggle.click();
    const panel = page.getByRole('region', { name: 'Places in Journey Bletchport' });
    const placeRow = panel.locator('li[data-place="Journey Lighthouse"]');
    await expect(placeRow.locator('.wsg-weather-tag--inherit')).toHaveText('Inherits weather');
    // A place never exports alone; the world's card exports the whole tree.
    await expect(placeRow.locator('[title^="Export"]')).toHaveCount(0);
    await expect(card.locator('[title="Export .fpworld"]')).toHaveCount(1);
    await expect(
      page.getByRole('button', { name: 'Model-made', exact: true }),
    ).toBeVisible();

    // ── The editor pre-selects the parent, offer from the law endpoint ──
    await placeRow.locator('[title="Edit"]').click();
    await expect(page.locator('select[aria-label="Part of"]')).toHaveValue(rootId);
    await expect(page.getByText('Inherit from Journey Bletchport')).toBeVisible();
    await page.getByRole('button', { name: 'Cancel', exact: true }).click();

    // ── Add a place inside: the editor speaks of a place in its parent ──
    await panel.getByRole('button', { name: '＋ Add a place', exact: true }).click();
    await expect(page.locator('.world-edit h3')).toHaveText('Add a place to Journey Bletchport');
    await expect(page.getByRole('button', { name: 'Add place', exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Cancel', exact: true }).click();

    // ── Delete takes the whole place tree, and SAYS so first ────────────
    let confirmText = '';
    page.on('dialog', (d) => (confirmText = d.message()));
    acceptConfirms(true);
    await card.locator('[title="Delete"]').click();
    await expect
      .poll(() => list().then((ws) => ws.some((w) => w.name === 'Journey Bletchport')), {
        message: 'the root is deleted',
      })
      .toBe(false);
    expect(confirmText, 'the confirm names the places before they go').toContain(
      'The 1 place inside it will be deleted too.',
    );
    expect(
      (await list()).some((w) => w.name === 'Journey Lighthouse'),
      'the place went with its world, not into the library on its own',
    ).toBe(false);
    await expect(
      page.locator('.wsg-world-name', { hasText: /^Journey Lighthouse$/ }),
    ).toHaveCount(0);
  },
);
/** Open a world card's places panel. Going back to /worlds can keep the
 *  page mounted with the panel still open, so a blind click would close it. */
async function showPlaces(card: Locator) {
  const toggle = card.locator('[data-testid="world-places-toggle"]');
  await expect(toggle).toBeVisible();
  if ((await toggle.getAttribute('aria-expanded')) !== 'true') await toggle.click();
  await expect(toggle).toHaveAttribute('aria-expanded', 'true');
}

test(
  'starter worlds: the picker adds Harborside with its places, and the library shows them',
  { tag: SERIAL },
  async ({ page }) => {
    type Row = { id?: string; name: string; parentWorldId?: string | null };
    const list = async () =>
      ((await (await page.request.get('/api/worlds')).json()) as { worlds: Row[] }).worlds;
    const names = ['Harborside', 'The Quay', 'Lantern Street Market', 'Lighthouse Point'];
    const ours = (w: Row) => names.some((n) => w.name === n || w.name.startsWith(`${n} (`));
    const cleanup = async () => {
      for (const w of await list()) {
        if (ours(w)) await page.request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
      }
    };
    await cleanup();
    try {
      await openRoute(page, '/worlds');
      await page.locator('[data-testid="worlds-starter"]').click();
      const dialog = page.getByRole('dialog', { name: 'Starter worlds' });
      await expect(dialog).toBeVisible();
      await expect(dialog.locator('[data-testid^="starter-row-"]')).toHaveCount(7);
      const row = dialog.locator('[data-testid="starter-row-harborside"]');
      await expect(row).toContainText('Temperate');
      await expect(row).toContainText('3 places');
      await row.getByRole('button', { name: 'Add Harborside', exact: true }).click();
      await expect(row).toContainText('Added as "Harborside".');
      await expect(
        row.getByRole('button', { name: 'Add Harborside again', exact: true }),
      ).toBeVisible();

      // Persisted through the importer: one root, its three places under it.
      await expect
        .poll(async () => (await list()).filter((w) => w.name === 'Harborside').length, {
          message: 'one Harborside root',
        })
        .toBe(1);
      const rows = await list();
      const rootId = rows.find((w) => w.name === 'Harborside')!.id;
      expect(
        rows
          .filter((w) => w.parentWorldId === rootId)
          .map((w) => w.name)
          .sort(),
      ).toEqual(['Lantern Street Market', 'Lighthouse Point', 'The Quay']);

      await dialog.getByRole('button', { name: 'Close', exact: true }).click();
      await expect(dialog).toBeHidden();
      // The page took the refreshed list: no reload needed to see it.
      const card = page.locator('.wsg-world-card').filter({ hasText: 'Harborside' });
      await expect(card).toHaveCount(1);
      await showPlaces(card);
      await expect(page.getByRole('region', { name: 'Places in Harborside' })).toContainText(
        'The Quay',
      );

      // And it is a stored world, not page state.
      await openRoute(page, '/worlds');
      await showPlaces(page.locator('.wsg-world-card').filter({ hasText: 'Harborside' }));
      await expect(page.getByRole('region', { name: 'Places in Harborside' })).toContainText(
        'Lighthouse Point',
      );
    } finally {
      await cleanup();
    }
  },
);
test('both Settings prompt slots pick from one pool of saved prompts, never a built-in', { tag: SERIAL }, async ({ page, allowHttp, acceptConfirms }) => {
  // The taken-name refusal is a 409 on purpose.
  allowHttp((url, status) => status === 409 && /\/api\/saved-prompts(\?|$)/.test(url));
  type Saved = { name: string; content: string };
  type S = {
    systemPrompt?: string; groupSystemPrompt?: string;
    systemPromptName?: string | null; groupSystemPromptName?: string | null;
    savedPrompts?: Saved[];
  };
  const read = async () => (await (await page.request.get('/api/settings')).json()) as S;
  const original = await read();
  const name = 'E2E Porch Novel';
  try {
    await openRoute(page, '/settings');
    const one = page.locator('[data-section="general"] [data-testid="fallback-system-prompt"]');
    const group = page.locator('[data-section="general"] [data-testid="group-system-prompt"]');
    await one.getByRole('textbox', { name: 'Fallback system prompt', exact: true }).fill('E2E novel style.');
    await expect(one.getByTestId('fallback-system-prompt-badge')).toHaveText('Not saved');
    await one.getByRole('button', { name: 'Save as new…', exact: true }).click();
    await one.getByRole('textbox', { name: 'New prompt name', exact: true }).fill(name);
    await one.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(one.getByTestId('fallback-system-prompt-badge')).toHaveText(name);

    // The group slot loads the same prompt; the built-ins are not in the list.
    const pick = group.locator('select');
    await expect(pick.locator('option', { hasText: 'Group default' })).toHaveCount(0);
    await pick.selectOption({ label: name });
    const groupBox = group.getByRole('textbox', { name: 'Group system prompt', exact: true });
    await expect(groupBox).toHaveValue('E2E novel style.');
    await groupBox.fill('E2E novel style, for a crowd.');
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText(`${name} (edited)`);
    await group.getByRole('button', { name: `Save to “${name}”`, exact: true }).click();
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText(name);
    await expect(one.getByTestId('fallback-system-prompt-badge')).toHaveText(`${name} (edited)`);

    // Save as new never overwrites.
    await group.getByRole('button', { name: 'Save as new…', exact: true }).click();
    await group.getByRole('textbox', { name: 'New prompt name', exact: true }).fill(name);
    await group.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(group.getByRole('alert')).toContainText('already have a prompt called');

    // Reset to built-in, then Undo, keeps the pick.
    await group.getByRole('button', { name: 'Reset to built-in', exact: true }).click();
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText('Built-in: Group default');
    await group.getByRole('button', { name: 'Undo', exact: true }).click();
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText(name);

    await page.getByRole('button', { name: 'Save settings', exact: true }).click();
    await expect.poll(async () => (await read()).groupSystemPromptName).toBe(name);
    const after = await read();
    expect(after.systemPromptName).toBe(name);
    expect(after.groupSystemPrompt).toBe('E2E novel style, for a crowd.');
    expect(after.savedPrompts?.find((p) => p.name === name)?.content).toBe('E2E novel style, for a crowd.');

    await page.reload();
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText(name);

    // Deleting from one slot lets go of both slots' picks, on screen and saved.
    await one.locator('select').selectOption({ label: name });
    await expect(one.getByTestId('fallback-system-prompt-badge')).toHaveText(name);
    acceptConfirms(true);
    await group.getByRole('button', { name: `Delete “${name}”`, exact: true }).click();
    await expect(group.getByTestId('group-system-prompt-badge')).toHaveText('Not saved');
    await expect(one.getByTestId('fallback-system-prompt-badge')).toHaveText('Not saved');
    await page.getByRole('button', { name: 'Save settings', exact: true }).click();
    await expect.poll(async () => (await read()).groupSystemPromptName ?? null).toBeNull();
    expect((await read()).systemPromptName ?? null).toBeNull();
  } finally {
    await page.request.post('/api/saved-prompts/delete', { data: { name } });
    expect((await page.request.post('/api/settings', { data: {
      systemPrompt: original.systemPrompt ?? '',
      groupSystemPrompt: original.groupSystemPrompt ?? '',
      systemPromptName: original.systemPromptName ?? null,
      groupSystemPromptName: original.groupSystemPromptName ?? null,
    }})).ok()).toBe(true);
  }
});

// "Did time pass?" (#629): a line whose skip the reader reads one way and a
// plain count another way waits on the player. The fake backend reads
// 'the lantern gutters' as the next morning, slept; the line also counts
// eight hours, so the sheet asks, best guess first. Picking 8 hours lands
// the story clock at 9:40, not 8:00, and the line still gets its reply.
test('a skip the reader is unsure of asks "Did time pass?", and the pick moves the clock', { tag: SERIAL }, async ({ page, allowHttp }) => {
  allowHttp((url, status) => status === 409 && url.includes('/api/chat/skip-confirm'));
  type Realism = { realism?: { passageOfTimeDefault?: boolean } };
  const before = ((await (await page.request.get('/api/settings')).json()) as Realism).realism
    ?.passageOfTimeDefault;
  const setPot = (on: boolean) =>
    page.request.post('/api/settings', { data: { realism: { passageOfTimeDefault: on } } });
  expect((await setPot(true)).ok()).toBe(true);
  try {
    await openPorchChat(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    const clock = await page.request.post('/api/chat/tools/time', {
      data: { setClock: '2026-08-22T01:40:00' },
    });
    expect(clock.ok(), `setting the clock: ${clock.status()}`).toBe(true);

    const line = 'The lantern gutters out, and we sleep eight hours on the porch swing.';
    await sendLine(page, line);
    const sheet = page.getByRole('dialog', { name: 'Did time pass?' });
    await expect(sheet).toBeVisible({ timeout: 60_000 });
    await expect(sheet).toContainText("It's 1:40 AM now.");
    await expect(sheet.getByRole('button', { name: 'Next morning · 8:00 AM' })).toHaveAttribute('aria-pressed', 'true');
    await sheet.getByRole('button', { name: '8 hours · 9:40 AM' }).click();
    await sheet.getByRole('button', { name: 'Skip to 9:40 AM' }).click();
    await expect(sheet).toBeHidden();

    await expect(rows(page).filter({ hasText: line })).toHaveCount(1);
    await waitIdle(page);
    await expect(lastRow(page).locator('.bubble.ai')).toContainText(REPLY);
    const tools = (await (await page.request.get('/api/chat/tools')).json()) as {
      time: { storyClock: string };
    };
    expect(tools.time.storyClock).toMatch(/^2026-08-22T09:40/);

    // Answered, the question is gone for every client.
    const late = await page.request.post('/api/chat/skip-confirm', { data: {} });
    expect(late.status()).toBe(409);
  } finally {
    await setPot(before ?? false);
  }
});

// Stories set in Worlds (docs/design/stories-in-worlds.md §5): the Idea step
// picks a world from the library, the card and the rail name it, and the pick
// is saved with the draft on Next, so the shelf row and the project carry it.
test('New Story can be set in a world: the Idea card names it and Next saves it', async ({ page }) => {
  type Row = { id?: string; name: string };
  const list = async () => ((await (await page.request.get('/api/worlds')).json()) as { worlds: Row[] }).worlds;
  const cleanup = async () => {
    for (const w of await list()) {
      if (w.name.startsWith('Journey World')) await page.request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
    }
    const stories = ((await (await page.request.get('/api/stories')).json()) as { stories: { id: string; title: string }[] }).stories ?? [];
    for (const s of stories) if (s.title === 'World Journey') await page.request.post(`/api/stories/${s.id}/delete`);
  };
  await cleanup();
  const create = (data: Record<string, unknown>) => page.request.post('/api/worlds', { data: { ...data, create: true } });
  expect((await create({ name: 'Journey World Town', description: 'A town of honey stone.', climateEnabled: true })).ok()).toBe(true);
  const townId = (await list()).find((w) => w.name === 'Journey World Town')!.id!;
  expect((await create({ name: 'Journey World Tea Rooms', description: 'Steam and gossip.', climateEnabled: false, parentWorldId: townId })).ok()).toBe(true);
  try {
    await openRoute(page, '/stories/new');
    await page.getByTestId('story-choose-world').click();
    const picker = page.getByTestId('story-world-picker');
    await expect(picker).toContainText('Journey World Tea Rooms');
    await picker.getByTestId(`story-world-row-${townId}`).click();
    await expect(page.getByTestId('story-world-name')).toHaveText('Journey World Town');
    await expect(page.getByTestId('story-world-detail')).toContainText('1 place');
    // The rail is a wide-screen thing (the phone sums up on a later "Ready?" page), so the card is the check.

    await page.getByTestId('story-title').fill('World Journey');
    await page.getByTestId('story-concept').fill('Tea, gossip and a locked door in the town.');
    await page.getByTestId('story-setup-next').click();
    await expect(page.getByTestId('story-setup-step')).toHaveText('Cast');

    // Next saved the draft: the project carries the world, and the shelf row names it.
    const stories = ((await (await page.request.get('/api/stories')).json()) as { stories: { id: string; title: string; worldName?: string }[] }).stories;
    const saved = stories.find((s) => s.title === 'World Journey');
    expect(saved?.worldName).toBe('Journey World Town');
    const project = (await (await page.request.get(`/api/stories/${saved!.id}`)).json()) as { world_id?: string; world_name?: string };
    expect(project.world_name).toBe('Journey World Town');
    expect(project.world_id).toBeTruthy();
    const summary = (await (await page.request.get(`/api/stories/world?place=${encodeURIComponent(project.world_id!)}`)).json()) as { ok: boolean; worldName: string };
    expect(summary).toMatchObject({ ok: true, worldName: 'Journey World Town' });

    // The shelf names the world on the wide book and on the phone row alike.
    await openRoute(page, '/stories');
    await expect(page.getByTestId(`story-book-world-${saved!.id}`)).toContainText('Journey World Town');
  } finally {
    await cleanup();
  }
});

// "Write a story here" on the Worlds page (docs/design/stories-in-worlds.md §3.4):
// the world card opens New Story with that world already on the Idea card.
test('Write a story here on a world card opens New Story set in that world', async ({ page }) => {
  type Row = { id?: string; name: string };
  const list = async () => ((await (await page.request.get('/api/worlds')).json()) as { worlds: Row[] }).worlds;
  const cleanup = async () => {
    for (const w of await list()) {
      if (w.name.startsWith('Journey Here')) await page.request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
    }
  };
  await cleanup();
  const made = await page.request.post('/api/worlds', { data: { name: 'Journey Here Harbour', description: 'Salt and rope.', climateEnabled: true, create: true } });
  expect(made.ok()).toBe(true);
  const id = (await list()).find((w) => w.name === 'Journey Here Harbour')!.id!;
  try {
    await openRoute(page, '/worlds');
    await page.getByTestId(`world-write-story-${id}`).click();
    await expect(page).toHaveURL(/\/stories\/new$/);
    await expect(page.getByTestId('story-world-name')).toHaveText('Journey Here Harbour');
    await expect(page.getByTestId('story-world-detail')).toContainText('the world at large');
  } finally {
    await cleanup();
  }
});

// Stories from group chats (docs/design/stories-from-group-chats.md §5): a
// group chat the user wrote in is offered by New Story's Choose a chat…, and
// picking it casts the whole roster with the first member as the lead.
test.describe.serial('Stories from group chats', { tag: SERIAL }, () => {
  let groupId = '';
  let storyId = '';
  test.afterEach(async ({ request }) => {
    if (storyId) {
      const gone = await request.post(`/api/stories/${storyId}/delete`);
      expect(gone.ok(), `removing the story this spec made: ${gone.status()}`).toBe(true);
      storyId = '';
    }
    if (groupId) {
      const gone = await request.post(`/api/groups/${groupId}/delete`);
      expect(gone.ok(), `removing the group this spec made: ${gone.status()}`).toBe(true);
      groupId = '';
    }
  });

  test('a story starts from a group chat with its roster as the cast', async ({ page, request }) => {
    const chars = (await (await request.get('/api/characters')).json()) as { id: string; name: string }[];
    const memberIds = ['Porch Tester', 'Second Guest'].map((n) => chars.find((c) => c.name === n)!.id);
    const name = `Story Crew ${test.info().project.name}`;
    const created = await request.post('/api/groups', { data: { name, memberIds } });
    expect(created.ok(), `create group: ${created.status()}`).toBe(true);
    groupId = ((await created.json()) as { id: string }).id;

    // A chat the user never wrote in is no story: open the group and say one thing.
    await openRoute(page, '/');
    await page.locator('.lib-card.group-card', { hasText: name }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await sendLine(page, 'Who left the porch light on?');
    await waitIdle(page);

    await openRoute(page, '/stories');
    await page.getByTestId('story-new').click();
    await expect(page).toHaveURL(/\/stories\/new$/);
    const title = `Crew Story ${test.info().project.name}`;
    await page.getByTestId('story-title').fill(title);
    await page.getByTestId('story-choose-chat').click();
    const picker = page.getByTestId('story-chat-picker');
    // Search finds the group by a member's name; the row names the group and its roster.
    await picker.getByTestId('story-chat-search').fill('second guest');
    const row = picker.locator('button[data-testid^="story-chat-"]', { hasText: name }).first();
    await expect(row).toContainText('Porch Tester & Second Guest');
    await expect(row).toContainText('group');
    await row.click();
    await expect(picker).toHaveCount(0);

    // The Idea card shows the group, its roster, and the seeded concept.
    await expect(page.getByTestId('story-chat-name')).toHaveText(name);
    await expect(page.getByTestId('story-chat-detail')).toContainText('Porch Tester & Second Guest');
    await expect(page.getByTestId('story-concept')).toHaveValue(/between Porch Tester & Second Guest and /);

    await page.getByTestId('story-setup-next').click();
    await expect(page.getByTestId('story-setup-step')).toHaveText('Cast');
    const cast = page.locator('[data-testid^="story-cast-"]');
    await expect(cast).toHaveCount(2);
    await expect(cast.first()).toContainText('Porch Tester');
    await expect(cast.first()).toContainText('From the group chat');
    await expect(cast.first().getByRole('button', { name: 'Protagonist', exact: true })).toHaveClass(/\bon\b/);
    await expect(cast.nth(1)).toContainText('Second Guest');
    await expect(cast.nth(1).getByRole('button', { name: 'Supporting', exact: true })).toHaveClass(/\bon\b/);

    // The saved story carries the group, every member's card from the group's rows, and the lead.
    const list = ((await (await request.get('/api/stories')).json()) as { stories: { id: string; title: string }[] }).stories;
    storyId = list.find((s) => s.title === title)!.id;
    const story = (await (await request.get(`/api/stories/${storyId}`)).json()) as {
      chat_group_id?: string; chat_group_name?: string; chat_history_character_ids: string[];
      chat_history_session_ids?: string[]; character_card_snapshots: Record<string, string>[];
    };
    expect(story.chat_group_id).toBe(groupId);
    expect(story.chat_group_name).toBe(name);
    expect(story.chat_history_character_ids).toHaveLength(2);
    expect(story.chat_history_session_ids).toHaveLength(1);
    expect(story.character_card_snapshots.map((s) => [s.name, s.role])).toEqual([
      ['Porch Tester', 'Protagonist'],
      ['Second Guest', 'Supporting'],
    ]);
    expect(story.character_card_snapshots[0].description).toBe('Exists only inside the web UI browser E2E.');
  });

  // Chat tools → Our story in a group chat: the Lead select picks who leads,
  // and Turn this chat into a story sends it (desktop dialog's Lead row parity).
  test('the chat tools turn a group chat into a story led by the picked member', async ({ page, request }) => {
    const chars = (await (await request.get('/api/characters')).json()) as { id: string; name: string }[];
    const memberIds = ['Porch Tester', 'Second Guest'].map((n) => chars.find((c) => c.name === n)!.id);
    const name = `Lead Crew ${test.info().project.name}`;
    const created = await request.post('/api/groups', { data: { name, memberIds } });
    expect(created.ok(), `create group: ${created.status()}`).toBe(true);
    groupId = ((await created.json()) as { id: string }).id;

    await openRoute(page, '/');
    await page.locator('.lib-card.group-card', { hasText: name }).locator('.lib-open').click();
    await expect(page.locator('.chat-view')).toBeVisible();
    await waitIdle(page);
    await sendLine(page, 'Who takes the first watch?');
    await waitIdle(page);

    const before = new Set(
      ((await (await request.get('/api/stories')).json()) as { stories: { id: string }[] }).stories.map((s) => s.id),
    );
    // The composer's Chat Management folder opens Turn Into a Story in its
    // own sheet at every width (PR 1b: the phone gets the folder too).
    await page.locator('.chat-mgmt-btn').click();
    await page.getByRole('menuitem', { name: /Turn Into a Story/ }).click();
    const panel = page.getByRole('dialog', { name: 'Turn Into a Story' });
    const lead = panel.getByTestId('story-lead');
    await expect(lead.locator('option')).toHaveText(['Porch Tester', 'Second Guest', 'You']);
    await lead.selectOption({ label: 'Second Guest' });
    await panel.getByTestId('story-from-chat').click();
    await expect(panel.getByText(/^Created ".+" — open Stories to run it\.$/)).toBeVisible();

    const after = ((await (await request.get('/api/stories')).json()) as { stories: { id: string }[] }).stories;
    storyId = after.find((s) => !before.has(s.id))!.id;
    const story = (await (await request.get(`/api/stories/${storyId}`)).json()) as {
      chat_group_id?: string; character_card_snapshots: Record<string, string>[];
    };
    expect(story.chat_group_id).toBe(groupId);
    expect(story.character_card_snapshots.map((s) => [s.name, s.role])).toEqual([
      ['Porch Tester', 'Supporting'],
      ['Second Guest', 'Protagonist'],
    ]);
  });
});

test(
  'create a group in a world, at a place that is not the star',
  { tag: SERIAL },
  async ({ page }) => {
    const request = page.request;
    const list = async () =>
      ((await (await request.get('/api/worlds')).json()) as {
        worlds: { id?: string; name: string }[];
      }).worlds;
    const groupIds = async () =>
      ((await (await request.get('/api/groups')).json()) as { groups: { id: string }[] }).groups.map(
        (g) => g.id,
      );
    for (const w of await list()) {
      if (w.name.startsWith('Journey Meet '))
        await request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
    }
    const before = await groupIds();
    try {
      // ── A world with a starred place and one more ─────────────────────
      const root = await request.post('/api/worlds', {
        data: { name: 'Journey Meet Vale', climateEnabled: true, create: true },
      });
      expect(root.ok(), 'create the world').toBe(true);
      const valeId = (await list()).find((w) => w.name === 'Journey Meet Vale')!.id!;
      for (const name of ['Journey Meet Mill', 'Journey Meet Bridge']) {
        const placed = await request.post('/api/worlds', {
          data: { name, climateEnabled: false, parentWorldId: valeId, create: true },
        });
        expect(placed.ok(), `create ${name}`).toBe(true);
      }
      const ids = new Map((await list()).map((w) => [w.name, w.id!]));
      const starred = await request.post('/api/worlds/default-place', {
        data: { worldId: valeId, placeId: ids.get('Journey Meet Mill') },
      });
      expect(starred.ok(), 'star the mill').toBe(true);

      // ── Members, name, then the Setting step ──────────────────────────
      await openRoute(page, '/create-group');
      await page.locator('.grp-card', { hasText: 'Porch Tester' }).first().click();
      await page.locator('.grp-card', { hasText: 'Second Guest' }).first().click();
      await page.getByRole('button', { name: 'Next →' }).click();
      await page.getByPlaceholder('Name this group').fill('Journey Meet Group');
      await page.getByRole('button', { name: 'Next →' }).click();
      await expect(page.getByText('Where does the group meet?')).toBeVisible();

      await page.getByTestId(`group-setting-world-${valeId}`).click();
      const summary = page.getByTestId('group-setting-summary');
      await expect(summary).toContainText('New chats start at Journey Meet Mill in Journey Meet Vale.');
      await page.getByTestId(`group-setting-place-${ids.get('Journey Meet Bridge')}`).click();
      await expect(summary).toContainText('New chats start at Journey Meet Bridge in Journey Meet Vale.');

      // Changed with the seven-step web wizard: Create moved to Review, so
      // the journey walks Realism, Opening and Prompts & Lore on the way.
      // ── Realism, with Group Dynamics inside for a pair ────────────────
      await page.getByRole('button', { name: 'Next →' }).click();
      await expect(page.getByText('Realism Engine for this group')).toBeVisible();
      await expect(page.getByTestId('group-dynamics')).toBeVisible();
      // ── Opening: set where the Setting step put the group ──────────────
      await page.getByRole('button', { name: 'Next →' }).click();
      await expect(page.getByTestId('group-opening-setting')).toContainText(
        'New chats start at Journey Meet Bridge in Journey Meet Vale.',
      );
      await page.getByPlaceholder('The scene opens with...').fill('The bridge sways in the rain.');
      // ── Prompts & Lore on one page ─────────────────────────────────────
      await page.getByRole('button', { name: 'Next →' }).click();
      await expect(page.getByRole('heading', { name: 'Group System Prompt' })).toBeVisible();
      await page.getByTestId('group-lore-add').click();
      await page.getByLabel('Entry content').fill('The bridge was built by the first settlers.');
      // ── Review names each step's choice ────────────────────────────────
      await page.getByRole('button', { name: 'Next →' }).click();
      const review = page.getByTestId('group-review');
      await expect(review).toContainText('Journey Meet Bridge in Journey Meet Vale');
      await expect(review).toContainText('Custom first message');
      await expect(review).toContainText('1 lore entry');

      await page.getByRole('button', { name: /Create & open/ }).click();
      await expect(page.locator('.chat-view')).toBeVisible();

      // ── The group stored the place itself, so new chats start there ───
      const made = (await groupIds()).filter((id) => !before.includes(id));
      expect(made, 'exactly one group was made').toHaveLength(1);
      const worlds = (await (await request.get(`/api/groups/${made[0]}/worlds`)).json()) as {
        settingId: string | null;
        loreIds: string[];
      };
      expect(worlds.settingId).toBe(ids.get('Journey Meet Bridge'));
      expect(worlds.loreIds).toEqual([]);
    } finally {
      for (const id of await groupIds()) {
        if (!before.includes(id)) await request.post(`/api/groups/${id}/delete`);
      }
      for (const w of await list()) {
        if (w.name.startsWith('Journey Meet '))
          await request.post(`/api/worlds/${encodeURIComponent(w.name)}/delete`);
      }
    }
  },
);

// REWRITTEN for the Edit group rework (docs/design/group-editor.md). The old
// journey drove the Group Settings sheet's "Realism for new chats" switches,
// which no longer exist: Realism and Needs for new chats are now set per member
// on the member's own card (the same Realism block as a 1:1 editor), and are
// saved to the member's copy inside the group. Same intent, new surface: the
// switches save, Needs follows Realism, and a group made on the web shows no
// forked-group notice.
test("a member's card switches Realism and Needs for the group's new chats", { tag: SERIAL }, async ({ page }) => {
  const request = page.request;
  const chars = (await (await request.get('/api/characters')).json()) as { id: string; name: string }[];
  const memberIds = ['Porch Tester', 'Second Guest'].map((n) => chars.find((c) => c.name === n)!.id);
  const name = `New Chats Crew ${test.info().project.name}`;
  const created = await request.post('/api/groups', { data: { name, memberIds } });
  expect(created.ok(), `create group: ${created.status()}`).toBe(true);
  const groupId = ((await created.json()) as { id: string }).id;
  type Groups = { groups?: { id: string; members: { id: string }[] }[] };
  const groups = ((await (await request.get('/api/groups')).json()) as Groups).groups ?? [];
  const memberId = groups.find((g) => g.id === groupId)!.members[0].id;
  const realism = async () =>
    (
      (await (await request.get(`/api/groups/${groupId}/members/${memberId}/detail`)).json()) as {
        realism: { realismEnabled: boolean; needsSimEnabled: boolean };
      }
    ).realism;
  const edit = async () => {
    await openRoute(page, `/groups/${groupId}/members/${memberId}/edit`);
    await expect(page.getByText(/You're editing .* in .* only\./)).toBeVisible();
  };
  const save = async () => {
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Save', exact: true })).toHaveCount(0);
    // Save's leave() history-backs to the group editor, and that popstate is
    // async: a goto issued before it lands pushes the member-edit entry and
    // the late back() pops it right off (desktop-Chromium timing; trace of
    // this test's failure: no members/<id>/detail fetch after the third
    // goto, group editor's /detail+/stats instead). Wait for the router to
    // arrive before reopening the card.
    await expect(page).toHaveURL(/#\/groups\/[^/]+\/edit$/);
  };
  try {
    await edit();
    const engine = page.getByRole('checkbox', { name: /^Enable Realism Engine/ });
    const needs = page.getByRole('checkbox', { name: /^Needs Simulation/ });
    await expect(engine).toBeChecked();
    await expect(needs).toBeChecked();
    await needs.uncheck();
    await save();
    await expect.poll(async () => (await realism()).needsSimEnabled).toBe(false);
    expect((await realism()).realismEnabled).toBe(true);

    await edit();
    await page.getByRole('checkbox', { name: /^Enable Realism Engine/ }).uncheck();
    // Needs only shows while the engine is on.
    await expect(page.getByRole('checkbox', { name: /^Needs Simulation/ })).toHaveCount(0);
    await save();
    await expect.poll(async () => (await realism()).realismEnabled).toBe(false);

    await edit();
    await page.getByRole('checkbox', { name: /^Enable Realism Engine/ }).check();
    await save();
    await expect.poll(async () => (await realism()).realismEnabled).toBe(true);

    // A group made on the web (not from a 1:1) shows no forked-group notice.
    const fork = (await (await request.get(`/api/groups/${groupId}/new-chats`)).json()) as { forkSource: unknown };
    expect(fork.forkSource).toBeNull();
  } finally {
    // Save returns to the group editor, whose stats card refetches
    // /api/groups/<id>/stats on mount; deleting first races that fetch
    // (trace run 43389757090: delete mono 196765.2, the stats 404 at
    // 196804.9). Leave the page first so nothing polls the deleted group.
    await openRoute(page, '/');
    await request.post(`/api/groups/${groupId}/delete`);
  }
});

// Backups & restore: a snapshot made from the web holds the settings too,
// a restore waits for the desktop's next launch behind the password
// step-up, and cancelling it leaves nothing waiting.
test('a web snapshot restore waits for the next launch and can be cancelled', { tag: SERIAL }, async ({ page }) => {
  const request = page.request;
  const state = async () =>
    (await (await request.get('/api/backups')).json()) as {
      snapshots: { id: string; hasSettings: boolean; hasFiles?: boolean }[];
      pending: { kind: string; withFiles?: boolean } | null;
    };
  try {
    await openRoute(page, '/backups');
    await page.getByRole('button', { name: 'Create backup now' }).click();
    await expect(page.getByText('Backup created.')).toBeVisible();
    const made = (await state()).snapshots[0];
    expect(made.hasSettings).toBe(true);
    // The sandboxed library has character pictures, so the snapshot keeps files too.
    expect(made.hasFiles).toBe(true);

    const row = page.locator('.backup-list li').first();
    await expect(row).toContainText('library, settings and files');
    await row.getByRole('button', { name: 'Restore', exact: true }).click();
    await expect(row.getByText('Also restore settings and files')).toBeVisible();
    const go = row.getByRole('button', { name: 'Restore this backup' });
    await expect(go).toBeDisabled();
    await row.getByLabel('Web login password').fill(process.env.FPAI_PASSWORD!);
    await go.click();
    await expect(page.getByTestId('pending-restore')).toContainText('library, settings and files');
    expect((await state()).pending?.kind).toBe('snapshot');
    expect((await state()).pending?.withFiles).toBe(true);

    await page.getByRole('button', { name: 'Cancel restore' }).click();
    await expect(page.getByTestId('pending-restore')).toHaveCount(0);
    expect((await state()).pending).toBeNull();
  } finally {
    await request.delete('/api/backups/pending');
  }
});

// Porch Life's Realism Engine is the permission: off, the chat's own Realism
// switch greys out at the chat's choice and says where to look; back on, the
// existing-chats question offers to switch it on where it is off.
test('Porch Life Realism off greys the chat\'s Realism switch; on again asks about chats that have it off', { tag: SERIAL }, async ({ page }) => {
  const request = page.request;
  type S = { realism?: { realismAllowed?: boolean } };
  type T = { realismEnabled: boolean; realismSwitch?: boolean };
  const allowedBefore = ((await (await request.get('/api/settings')).json()) as S).realism?.realismAllowed ?? true;
  const setAllowed = (on: boolean) => request.post('/api/settings', { data: { realism: { realismAllowed: on } } });
  const setOwn = (on: boolean) => request.post('/api/chat/tools/toggle', { data: { name: 'realism', value: on } });
  await openPorchChat(page);
  const tools = (await (await request.get('/api/chat/tools')).json()) as T;
  const ownBefore = tools.realismSwitch ?? tools.realismEnabled;
  try {
    // This chat's own switch off, so turning the engine back on has a chat to ask about.
    expect((await setOwn(false)).ok()).toBe(true);
    expect((await setAllowed(false)).ok()).toBe(true);
    await openPorchChat(page);
    // The sidebar is the wide column at ≥1024 and the drawer below (PR 1b).
    await openSidebar(page);
    const panel = sidebarPanel(page);
    const own = panel.getByRole('checkbox', { name: 'Realism engine', exact: true });
    await expect(own).toBeDisabled();
    await expect(own).not.toBeChecked();
    await expect(panel).toContainText('The Realism Engine is off in Porch Life');

    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    const card = page.getByTestId('porch-life-card');
    const engine = card.getByRole('switch', { name: 'Realism Engine', exact: true });
    await expect(engine).not.toBeChecked();
    await engine.check();
    const dialog = page.getByRole('dialog', { name: 'Realism is on' });
    await expect(dialog).toBeVisible();
    await expect(dialog).toContainText(/Turn it on in (that chat|those \d+ chats) too/);
    await dialog.getByRole('button', { name: 'Done', exact: true }).click();
    await expect(dialog).toBeHidden();
    expect(((await (await request.get('/api/settings')).json()) as S).realism?.realismAllowed).toBe(true);
    const after = (await (await request.get('/api/chat/tools')).json()) as T;
    expect(after.realismSwitch, 'Done with the switch off changes no chat').toBe(false);
  } finally {
    await setAllowed(allowedBefore);
    await setOwn(ownBefore);
  }
});

test('Group presence context sits after The Journal and persists its switch', { tag: SERIAL }, async ({ page }) => {
  const request = page.request;
  type S = { realism?: { groupPresenceContextEnabled?: boolean } };
  const before = ((await (await request.get('/api/settings')).json()) as S).realism?.groupPresenceContextEnabled ?? false;
  const readBack = async () =>
    ((await (await request.get('/api/settings')).json()) as S).realism?.groupPresenceContextEnabled ?? false;
  const setViaApi = (on: boolean) => request.post('/api/settings', { data: { realism: { groupPresenceContextEnabled: on } } });
  try {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    const card = page.getByTestId('porch-life-card');
    const memory = card.locator('.pl-group').filter({ hasText: 'Memory & Heart' });
    await expect(memory).toContainText('Group presence context');
    await expect(memory).toContainText('Limit what group members know about scenes they missed.');
    await expect(memory).toContainText('Older or imported scenes with unknown attendance stay readable and are shown to every member.');
    const labels = await memory.locator('.pl-label').allTextContents();
    const journal = labels.indexOf('The Journal');
    const presence = labels.indexOf('Group presence context');
    const pockets = labels.indexOf('Pockets & Wardrobe');
    expect(presence).toBeGreaterThan(journal);
    expect(labels[presence - 1]).toBe('Promises');
    expect(presence).toBeLessThan(pockets);

    const sw = memory.getByRole('switch', { name: 'Group presence context', exact: true });
    await expect(sw).not.toBeChecked();
    await sw.check();
    await expect.poll(readBack).toBe(true);
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    await expect(page.getByTestId('porch-life-card').getByRole('switch', { name: 'Group presence context', exact: true })).toBeChecked();
    await page.getByTestId('porch-life-card').getByRole('switch', { name: 'Group presence context', exact: true }).uncheck();
    await expect.poll(readBack).toBe(false);
  } finally {
    await setViaApi(before);
  }
});

// New group on the phone: each member's Realism card starts at what their
// character card says, not the neutral seed (bond 35, trust 40), and the
// group's first chat starts them there. Two characters are made for this
// test and go again with the group.
test('a new group starts each member from their character card', { tag: SERIAL }, async ({ page }) => {
  const tag = test.info().project.name;
  const make = async (name: string, realism: Record<string, unknown>) => {
    const r = await page.request.post('/api/characters/create', { data: { name, firstMessage: 'Evening.', ...realism } });
    expect(r.ok(), `create ${name}: ${r.status()}`).toBe(true);
    return String(((await r.json()) as { id: string | number }).id);
  };
  const groupIds = async () =>
    ((await (await page.request.get('/api/groups')).json()) as { groups: { id: string }[] }).groups.map((g) => g.id);
  const wary = `Wary ${tag}`;
  const fond = `Fond ${tag}`;
  const ids = [
    await make(wary, { shortTermBond: -150, longTermBond: -120, trustLevel: -60, characterEmotion: 'guarded' }),
    await make(fond, { shortTermBond: 160, longTermBond: 140, trustLevel: 80, characterEmotion: 'fond' }),
  ];
  const before = await groupIds();
  try {
    await openRoute(page, '/create-group');
    const search = page.getByPlaceholder('Search characters…');
    for (const name of [wary, fond]) {
      await search.fill(name);
      await page.locator('.grp-card', { hasText: name }).click();
    }
    const next = page.getByRole('button', { name: 'Next →' });
    while (!(await page.getByText('Realism Engine for this group').isVisible())) await next.click();

    const summary = (id: string) => page.getByTestId(`group-realism-member-${id}`).locator('summary');
    await expect(summary(ids[0])).toContainText('guarded • Bond -150 / Trust -60');
    await expect(summary(ids[1])).toContainText('fond • Bond 160 / Trust 80');

    const open = page.getByRole('button', { name: '👥 Create & open' });
    while (!(await open.isVisible())) await next.click();
    await open.click();
    await expect(page).toHaveURL(/\/chat$/);
    await expect.poll(async () => (await groupIds()).filter((id) => !before.includes(id)).length).toBe(1);

    // What the group saved, read back through the new chat's cast: each
    // member on their own card's side of neutral, never at 35 / 40.
    type Cast = { id: string; name: string }[];
    const cast = async () =>
      ((await (await page.request.get('/api/chat/state')).json()) as { cast?: Cast }).cast ?? [];
    await expect.poll(async () => (await cast()).length).toBe(2);
    const realismOf = async (name: string) => {
      const member = (await cast()).find((c) => c.name === name)!;
      const r = await page.request.get(`/api/chat/participant/${encodeURIComponent(member.id)}/realism`);
      expect(r.ok(), `${name}'s realism: ${r.status()}`).toBe(true);
      return (await r.json()) as {
        bond: { score: number };
        longTerm: { score: number };
        trust: { level: number };
        emotion: string;
      };
    };
    const w = await realismOf(wary);
    expect([w.bond.score < 0, w.longTerm.score < 0, w.trust.level < 0], 'Wary starts guarded').toEqual([
      true,
      true,
      true,
    ]);
    const f = await realismOf(fond);
    expect([f.bond.score > 100, f.longTerm.score > 100, f.trust.level > 40], 'Fond starts close').toEqual([
      true,
      true,
      true,
    ]);
  } finally {
    for (const id of await groupIds()) {
      if (!before.includes(id)) await page.request.post(`/api/groups/${id}/delete`);
    }
    for (const id of ids) await page.request.post(`/api/characters/${id}/delete`);
  }
});

// REWRITTEN for the Edit group rework. The old journey saved a member's start
// to the group's per-member seed and checked read-only "group lines" on the
// member editor; both are gone. A member's start (Realism, bonds, Needs) is now
// stored on the member's own copy in the group, edited with the same Realism
// block as a 1:1 card. Same intent: the start saves for the group's new chats
// (Long-Term Bond under its own key, Trust untouched) and never reaches the
// library character.
test("a member's start in the group's new chats saves to the member's copy", { tag: SERIAL }, async ({ page }) => {
  const request = page.request;
  const chars = (await (await request.get('/api/characters')).json()) as { id: string; name: string }[];
  const libId = chars.find((c) => c.name === 'Porch Tester')!.id;
  const memberIds = ['Porch Tester', 'Second Guest'].map((n) => chars.find((c) => c.name === n)!.id);
  const name = `Start Crew ${test.info().project.name}`;
  const created = await request.post('/api/groups', { data: { name, memberIds } });
  expect(created.ok(), `create group: ${created.status()}`).toBe(true);
  const groupId = ((await created.json()) as { id: string }).id;
  type Groups = { groups?: { id: string; members: { id: string; name: string }[] }[] };
  const groups = ((await (await request.get('/api/groups')).json()) as Groups).groups ?? [];
  const member = groups.find((g) => g.id === groupId)!.members.find((m) => m.name === 'Porch Tester')!;
  type Start = { realism: { longTermBond: number; trustLevel: number } };
  const memberStart = async () =>
    ((await (await request.get(`/api/groups/${groupId}/members/${member.id}/detail`)).json()) as Start).realism;
  const libraryStart = async () =>
    ((await (await request.get(`/api/characters/${libId}/detail`)).json()) as Start).realism;
  try {
    const before = await memberStart();
    const libBefore = await libraryStart();
    await openRoute(page, `/groups/${groupId}/members/${member.id}/edit`);
    await expect(page.getByText(/You're editing .* in .* only\./)).toBeVisible();

    const longTerm = page.locator('.realism-slider', { hasText: 'Long-Term Bond' }).locator('input');
    await longTerm.focus();
    await longTerm.press('End');
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Save', exact: true })).toHaveCount(0);
    await expect.poll(async () => (await memberStart()).longTermBond).toBe(300);
    expect((await memberStart()).trustLevel, 'Trust keeps its own value').toBe(before.trustLevel);
    expect(await libraryStart(), 'the library character is unchanged').toEqual(libBefore);
  } finally {
    // Same stats-poll race as the Realism/Needs journey above: leave the
    // group editor before deleting, or its stats card can poll the corpse.
    await openRoute(page, '/');
    await request.post(`/api/groups/${groupId}/delete`);
  }
});

test('image studio recent shelf keeps its keep choice across navigation', async ({page}) => {
  const before=await (await page.request.get('/api/image/recent')).json() as {limit:number};
  try {
    await openRoute(page,'/images');
    const shelf=page.getByTestId('studio-recent-shelf');
    await expect(shelf).toBeVisible();
    await shelf.getByLabel('How many Recent pictures to keep').selectOption('200');
    await expect(shelf).toContainText('of 200');
    await openRoute(page,'/models'); await openRoute(page,'/images');
    await expect(page.getByTestId('studio-recent-shelf').getByLabel('How many Recent pictures to keep')).toHaveValue('200');
    expect(((await (await page.request.get('/api/image/recent')).json()) as {limit:number}).limit).toBe(200);
  } finally {
    await page.request.post('/api/image/recent/limit',{data:{limit:before.limit}});
  }
});

// Generation presets (issue 686): a preset saved on Settings → Generation,
// linked to the chat model from the chat's model sheet, loads when the chat
// switches back to that model, with a toast whose Undo puts the values back.
// The stand-in backend lists one model, so the journey leaves it by the
// API and comes back to it through the sheet.
test('save a generation preset, link it, switch model, see it load, and Undo', { tag: SERIAL }, async ({ page }) => {
  type Snap = {
    backend: string; remoteApiUrl: string; remoteModelName: string;
    generation: { temperature: number };
  };
  const NAME = `Journey preset ${test.info().project.name}`;
  const settings = async () => (await (await page.request.get('/api/settings')).json()) as Snap;
  const presets = async () =>
    (await (await page.request.get('/api/gen-presets')).json()) as {
      model: { key: string; label: string } | null;
      links: Record<string, string>;
    };
  const before = await settings();
  const standInModel = before.remoteModelName;
  try {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'generation');
    const bar = page.getByTestId('gen-preset-bar');
    await expect(bar).toContainText('Generation preset');
    const temp = page
      .getByTestId('generation-fields')
      .locator('.slider-field', { hasText: 'Temperature' })
      .locator('input.slider-val');
    await temp.fill('1.35');
    await bar.getByRole('button', { name: 'Save as new…' }).click();
    await bar.getByLabel('New preset name').fill(NAME);
    await bar.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByTestId('gen-preset-badge')).toHaveText('Saved');
    await expect.poll(async () => (await settings()).generation.temperature).toBeCloseTo(1.35, 5);

    // Link it to the chat model from the chat's model sheet.
    await openPorchChat(page);
    await openModelSheet(page);
    const sheet = page.getByRole('dialog', { name: 'Change model' });
    await sheet.getByLabel('Generation preset for this model').selectOption(NAME);
    const key = (await presets()).model!.key;
    await expect.poll(async () => (await presets()).links[key]).toBe(NAME);
    await sheet.getByRole('button', { name: 'Close' }).click();

    // Leave for another model and cool the values down.
    const away = await page.request.post('/api/settings', {
      data: { remoteModelName: 'journey/elsewhere' },
    });
    expect(away.ok(), `switching away: ${away.status()}`).toBe(true);
    await expect.poll(async () => (await presets()).model?.key).not.toBe(key);
    const cool = await page.request.post('/api/settings', { data: { generation: { temperature: 0.5 } } });
    expect(cool.ok()).toBe(true);

    // Back to the linked model through the sheet: the preset loads.
    await openPorchChat(page);
    await openModelSheet(page);
    await sheet.locator('.model-picker-trigger').click();
    await sheet.locator('.mp-option', { hasText: standInModel }).first().click();
    const toast = page.getByTestId('gen-preset-toast');
    await expect(toast).toContainText(`writes with “${NAME}”`, { timeout: 15_000 });
    expect((await settings()).generation.temperature).toBeCloseTo(1.35, 5);

    await toast.getByRole('button', { name: 'Undo' }).click();
    await expect(toast).toHaveCount(0);
    await expect.poll(async () => (await settings()).generation.temperature).toBeCloseTo(0.5, 5);
    expect((await settings()).remoteModelName).toBe(standInModel);
  } finally {
    await page.request.post('/api/gen-presets/delete', { data: { name: NAME } });
    const back = await page.request.post('/api/settings', {
      data: {
        backend: before.backend,
        remoteApiUrl: before.remoteApiUrl,
        remoteModelName: before.remoteModelName,
        generation: { temperature: before.generation.temperature },
        currentPassword: process.env.FPAI_PASSWORD,
      },
    });
    expect(back.ok(), `restoring the model and values: ${back.status()}`).toBe(true);
  }
});

// The chat drawer's per-chat Generation (issue 686): a preset loaded into
// this chat and a value of its own land in the chat, not the global
// values, and Follow the model hands them all back.
test('the chat drawer loads a preset into this chat and follows the model again', { tag: SERIAL }, async ({ page }) => {
  const NAME = `Chat preset ${test.info().project.name}`;
  const chatGen = async () =>
    (await (await page.request.get('/api/chat/generation')).json()) as {
      genPresetName?: string | null; values?: Record<string, unknown>;
    };
  const globalTemp = async () =>
    ((await (await page.request.get('/api/settings')).json()) as { generation: { temperature: number } })
      .generation.temperature;
  const saved = await page.request.post('/api/gen-presets/save', { data: { name: NAME } });
  expect(saved.ok()).toBe(true);
  const wasGlobal = await globalTemp();
  try {
    await openPorchChat(page);
    await openChatSettings(page);
    const section = page.getByTestId('chat-generation');
    await expect(section).toContainText('Generation for this chat');
    await section.getByLabel('Preset for this chat').selectOption(NAME);
    await expect.poll(async () => (await chatGen()).genPresetName).toBe(NAME);
    await expect(section).toContainText(`Using “${NAME}”`);

    const temp = section.locator('.slider-field', { hasText: 'Temperature' }).locator('input.slider-val');
    await temp.fill('1.6');
    await expect.poll(async () => (await chatGen()).values?.temperature).toBe(1.6);
    expect(await globalTemp()).toBeCloseTo(wasGlobal, 5);

    await section.getByLabel('Preset for this chat').selectOption('');
    await expect.poll(async () => (await chatGen()).values ?? {}).toEqual({});
    await expect(section).toContainText('Following the model');
  } finally {
    await page.request.post('/api/chat/generation/preset', { data: { name: null } });
    await page.request.post('/api/gen-presets/delete', { data: { name: NAME } });
  }
});

test.describe.serial('editing a group member', { tag: SERIAL }, () => {
  test("open a group, edit a member's card, change a field, save: the library character is unchanged", async ({
    page,
  }) => {
    type Groups = { groups?: { id: string; name: string; members: { id: string; name: string }[] }[] };
    const characters = (await (await page.request.get('/api/characters')).json()) as { id: string; name: string }[];
    const porch = characters.find((c) => c.name === 'Porch Tester') ?? characters[0];
    const second = characters.find((c) => c.id !== porch.id) ?? porch;
    let groups = ((await (await page.request.get('/api/groups')).json()) as Groups).groups ?? [];
    let group = groups.find((g) => g.name === 'Journey Group');
    if (!group) {
      await page.request.post('/api/groups', {
        data: { name: 'Journey Group', memberIds: [porch.id, second.id] },
      });
      groups = ((await (await page.request.get('/api/groups')).json()) as Groups).groups ?? [];
      group = groups.find((g) => g.name === 'Journey Group');
    }
    const member = group!.members[0];
    const libraryBefore = (await (await page.request.get(`/api/characters/${porch.id}/detail`)).json()) as {
      description: string;
    };

    await openRoute(page, `/groups/${group!.id}/edit`);
    await page.getByRole('button', { name: new RegExp(`Edit ${member.name}.s card`) }).click();
    await expect(page.getByText(`You're editing ${member.name} in Journey Group only.`)).toBeVisible();
    await page.getByRole('textbox', { name: 'Description', exact: true }).fill('Changed only inside the group.');
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    // The editor closes once the save landed; only then read persisted state.
    await expect(page).toHaveURL(new RegExp(`#/groups/${group!.id}/edit$`));

    const inGroup = (await (
      await page.request.get(`/api/groups/${group!.id}/members/${member.id}/detail`)
    ).json()) as { description: string };
    expect(inGroup.description).toBe('Changed only inside the group.');
    const libraryAfter = (await (await page.request.get(`/api/characters/${porch.id}/detail`)).json()) as {
      description: string;
    };
    expect(libraryAfter.description).toBe(libraryBefore.description);
  });
});

// The AI creator's Realism step (PR 8c), after Greetings: the saved
// character's Porch Life values open there, and a change saves as you go,
// the Realism values alone (the first message typed on Greetings stays).
// A reload reads it back from the card. The character is deleted whatever
// happens.
test("the creator's Realism step saves Porch Life onto the saved character", async ({ page, allowHttp }) => {
  // The CI sandbox has no image engine, so a fresh character's portrait
  // request can answer 500 (the creator Greetings journey above fails the
  // same way there); that is the sandbox, not this step.
  allowHttp((url, status) => status === 500 && /\/api\/characters\/[^/]+\/avatar$/.test(url));
  const created = await page.request.post('/api/characters/create', {
    data: {
      name: `Realism Journey ${test.info().project.name}`,
      firstMessage: '*The lamp turns.* "You came."',
      realismEnabled: true,
      occupation: 'lighthouse keeper',
    },
  });
  expect(created.ok(), `create: ${created.status()}`).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  type Detail = { firstMessage: string; realism: { realismEnabled: boolean; occupation: string } };
  const detail = async () =>
    (await (await page.request.get(`/api/characters/${id}/detail`)).json()) as Detail;
  try {
    await openRoute(page, `/create-ai?greetings=${id}`);
    await expect(page.getByTestId('greetings-step')).toBeVisible();
    await page.getByRole('button', { name: /Next: Realism/ }).click();
    const step = page.getByTestId('realism-step');
    await expect(step).toBeVisible();
    await expect(step.getByRole('heading', { name: 'Porch Life' })).toBeVisible();
    await expect(page.getByTestId('work-occupation')).toHaveValue('lighthouse keeper');

    await page.getByTestId('work-occupation').fill('ferry pilot');
    await expect.poll(async () => (await detail()).realism.occupation, { message: 'occupation saved' }).toBe('ferry pilot');
    await page.getByRole('checkbox', { name: /^Enable Realism Engine/ }).uncheck();
    await expect
      .poll(async () => (await detail()).realism.realismEnabled, { message: 'engine switch saved' })
      .toBe(false);
    // The greetings were not sent back.
    expect((await detail()).firstMessage).toBe('*The lamp turns.* "You came."');

    await page.reload();
    await page.getByRole('button', { name: /Next: Realism/ }).click();
    await expect(page.getByTestId('work-occupation')).toHaveValue('ferry pilot');
    await expect(page.getByRole('checkbox', { name: /^Enable Realism Engine/ })).not.toBeChecked();

    await page.getByRole('button', { name: /Next: Review/ }).click();
    await expect(page.getByRole('heading', { name: 'Review' })).toBeVisible();
    await page.getByRole('button', { name: /Save & Finish/ }).click();
    await expect(page).toHaveURL(/\/$/);
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok(), `deleting the journey character: ${gone.status()}`).toBe(true);
  }
});

// Boons & Bogies phase 5 (§7): a new boon asks first. The stand-in backend's
// Growth pass proposes a boon whenever Boons & Bogies is offered; the card
// pops after the reply, and its Accept goes through the growth route's
// whitelist to the host — the click the phase-2 Undo never had.
test('a milestone asks first: Accept on the card keeps the new boon', { tag: SERIAL }, async ({ page }) => {
  const before = (await (await page.request.get('/api/settings')).json()) as {
    realism?: Record<string, unknown>;
  };
  const keys = ['characterEvolutionEnabled', 'boonsBogiesEnabled', 'milestonePopupsEnabled'];
  const restore = Object.fromEntries(keys.map((k) => [k, before.realism?.[k] ?? false]));
  const on = await page.request.post('/api/settings', {
    data: { realism: Object.fromEntries(keys.map((k) => [k, true])) },
  });
  expect(on.ok(), `turning Boons & Bogies on: ${on.status()}`).toBe(true);
  try {
    await openPorchChat(page);
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    await send(page, 'I pour us both a glass of lemonade.');
    const check = await page.request.post('/api/chat/tools/growth', { data: { action: 'check' } });
    expect(check.ok(), `running the Growth pass: ${check.status()}`).toBe(true);

    const card = page.getByRole('dialog', { name: 'Milestone: New boon' });
    await expect(card).toBeVisible({ timeout: 60_000 });
    await expect(card).toContainText('Pours a perfect glass of lemonade every time.');
    await card.getByRole('button', { name: 'Accept' }).click();
    await expect(card).toBeHidden();

    const moments = (await (await page.request.get('/api/chat/tools/growth/moments')).json()) as {
      moments: { title: string; status: string }[];
    };
    expect(moments.moments.find((m) => m.title === 'New boon')?.status).toBe('accepted');
  } finally {
    await page.request.post('/api/settings', { data: { realism: restore } });
  }
});

test('AI Review preserves a concurrent voice until explicit reapply and saves the accent', async ({ page, allowHttp, createVoiceCharacter }) => {
  const id = await createVoiceCharacter({ name: 'Voice Review Journey', description: 'A fictional keeper.', ttsVoice: 'savannah',
      zonosAccent: { id: 'irish', strength: 1.5 } });
  const path = '/api/characters/' + encodeURIComponent(id);
  const detail = async () => (await page.request.get(path + '/detail')).json();
  await page.goto('/#/create-ai?greetings=' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Next: Realism' }).click();
  await page.getByRole('button', { name: 'Next: Review' }).click();
  const voice = page.getByRole('region', {name: 'Voice', exact: true});
  await voice.getByLabel('Text-to-speech voice').selectOption('');
  await voice.getByLabel('ZONOS3 accent').selectOption('por');
  await expect(voice.getByLabel('Accent strength')).toHaveValue('0.5');
  const concurrent = await page.request.post(path, { data: {ttsVoice: 'wyatt', expectedVoice: 'savannah'} });
  expect(concurrent.ok()).toBeTruthy();
  allowHttp((url, code) => code === 409 && url.endsWith(path));
  const finish = page.getByRole('button', { name: 'Save & Finish' });
  const conflict = page.getByRole('dialog', {name:'Saved voice changed'});
  await finish.click();
  await conflict.getByRole('button', { name: 'Cancel' }).click();
  await expect(finish).toBeFocused();
  await finish.click();
  await conflict.getByRole('button', { name: 'Reapply my choice' }).click();
  await expect(finish).toBeFocused();
  expect((await detail()).ttsVoice).toBe('wyatt');
  await finish.click();
  await expect.poll(async () => (await detail()).ttsVoice ?? '').toBe('');
  expect((await detail()).zonosAccent).toEqual({ id: 'por', strength: 0.5 });
});

// Archive search reads saved greetings from the real local DB, without
// generating a reply, and opens the exact matched conversation.
test('archive search spans conversations, filters owners and opens a matched message', { tag: SERIAL }, async ({ page }, testInfo) => {
  const token = Date.now();
  const phrase = `Archive silver key ${token}`;
  const names = [`Archive Luna ${token}`, `Archive Sol ${token}`];
  const cards: { id: string; name: string }[] = [];
  const oldState = await (await page.request.get('/api/chat/state')).json() as {
    character?: { id: string }; groupId?: string; sessionId?: string;
  };
  let selectedSession: string | undefined;
  try {
    for (const name of names) {
      const created = await page.request.post('/api/characters/create', {
        data: { name, description: 'Synthetic saved-chat search fixture.', firstMessage: phrase },
      });
      expect(created.ok()).toBe(true);
      const library = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
      const card = library.find((c) => c.name === name)!;
      expect(card).toBeTruthy();
      cards.push(card);
      expect((await page.request.post('/api/chat/select', { data: { characterId: card.id } })).ok()).toBe(true);
      const fresh = await page.request.post('/api/chat/session', { data: { action: 'new' } });
      expect(fresh.ok()).toBe(true);
      const { sessionId } = await fresh.json() as { sessionId: string };
      if (name === names[0]) selectedSession = sessionId;
    }
    await openRoute(page, '/');
    await page.getByRole('button', { name: 'Search chats', exact: true }).click();
    const dialog = page.getByRole('dialog', { name: 'Search chats' });
    await expect(dialog).toBeVisible();
    await dialog.getByLabel('Keyword or exact phrase').fill(phrase);
    await dialog.getByRole('button', { name: 'Search', exact: true }).click();
    await expect(dialog.locator('.conv-item').filter({ hasText: names[0] }).first()).toContainText(phrase);
    await expect(dialog.locator('.conv-item').filter({ hasText: names[1] }).first()).toContainText(phrase);
    const chooser = dialog.getByLabel('Conversation owner');
    await chooser.selectOption(`character:${cards[0].id}`);
    await dialog.getByRole('button', { name: 'Search', exact: true }).click();
    await expect(dialog.locator('.conv-item').filter({ hasText: names[0] }).first()).toBeVisible();
    await expect(dialog.locator('.conv-item').filter({ hasText: names[1] })).toHaveCount(0);
    await testInfo.attach('archive-search-real', { body: await page.screenshot(), contentType: 'image/png' });
    // If a character's initial greeting was persisted before New Chat, both
    // are legitimate, so identify the exact target by the actual query API.
    const result = await (await page.request.post('/api/chat/archive-search', {
      data: { query: phrase, ownerKind: 'character', ownerId: cards[0].id },
    })).json() as { hits: { sessionId: string }[] };
    expect(result.hits.some((hit) => hit.sessionId === selectedSession)).toBe(true);
    const wanted = result.hits[0].sessionId;
    await dialog.locator('.conv-item').first().click();
    await expect(page.locator('.chat-title')).toContainText(names[0]);
    await expect(page.locator('.chat-messages').getByText(phrase, { exact: true })).toBeVisible();
    await expect.poll(async () => (await (await page.request.get('/api/chat/state')).json()).sessionId).toBe(wanted);
  } finally {
    if (oldState.groupId) await page.request.post('/api/chat/select-group', { data: { groupId: oldState.groupId } });
    else if (oldState.character?.id) await page.request.post('/api/chat/select', { data: { characterId: oldState.character.id } });
    if (oldState.sessionId) await page.request.post('/api/chat/session', { data: { sessionId: oldState.sessionId } });
    for (const card of cards) await page.request.post(`/api/characters/${card.id}/delete`);
  }
});

// Exercise the real service through the two history entry points. Deleting
// the active chat used to save it again while loading its replacement.
test('select and delete saved chats without recreating the active conversation', { tag: SERIAL }, async ({ page }) => {
  const name = `History deletion ${test.info().project.name}`;
  const created = await page.request.post('/api/characters/create', {
    data: { name, firstMessage: 'The porch is open.' },
  });
  expect(created.ok()).toBe(true);
  const id = String(((await created.json()) as { id: string | number }).id);
  const sessions = async () =>
    ((await (await page.request.get(`/api/chat/sessions?characterId=${encodeURIComponent(id)}`)).json()) as {
      sessions: { id: string; session_name?: string }[];
    }).sessions;
  try {
    await openRoute(page, '/');
    const card = page.locator('.lib-card', { hasText: name });
    await card.locator('.lib-open').click();
    await waitIdle(page);
    const first = (await sessions())[0].id;
    const rename = async (sessionId: string, sessionName: string) => {
      const response = await page.request.post('/api/chat/session', {
        data: { action: 'rename', sessionId, name: sessionName, description: '' },
      });
      expect(response.ok()).toBe(true);
    };
    await rename(first, 'Retained chat');
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    const second = (await sessions()).find((s) => s.id !== first)!.id;
    await rename(second, 'Old chat');
    await openConversations(page);
    await page.getByRole('button', { name: '+ Start New Chat' }).click();
    await waitIdle(page);
    const third = (await sessions()).find((s) => s.id !== first && s.id !== second)!.id;
    await rename(third, 'Current chat to delete');

    await openConversations(page);
    const history = page.getByRole('dialog', { name: 'Manage Chats' });
    await expect(history.locator('.conv-item.active')).toContainText('Current chat to delete');
    await history.getByRole('checkbox', { name: 'Select Old chat', exact: true }).check();
    await history.getByRole('checkbox', { name: 'Select Current chat to delete', exact: true }).check();
    await expect(history).toContainText('2 selected');
    await history.getByRole('button', { name: 'Delete selected' }).click();
    const confirm = page.locator('.modal', { hasText: 'Delete 2 Chats?' });
    await confirm.getByRole('button', { name: 'Cancel' }).click();
    expect((await sessions()).map((s) => s.id)).toHaveLength(3);
    await history.getByRole('button', { name: 'Delete selected' }).click();
    await confirm.getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(history).toBeHidden();
    await waitIdle(page);
    await expect.poll(async () => (await sessions()).map((s) => s.id)).toEqual([first]);
    const state = await (await page.request.get('/api/chat/state')).json() as { sessionId: string | null };
    expect(state.sessionId).toBe(first);

    await openRoute(page, '/');
    await card.getByRole('button', { name: 'More actions' }).click();
    await page.getByRole('menuitem', { name: 'Manage Chats' }).click();
    await expect(history).toContainText('Retained chat');
    await history.getByRole('button', { name: 'Select all' }).click();
    await history.getByRole('button', { name: 'Delete selected' }).click();
    await page.locator('.modal', { hasText: 'Delete Chat?' }).getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(history).toContainText('No previous chats found.');
    expect(await sessions()).toEqual([]);
  } finally {
    const gone = await page.request.post(`/api/characters/${id}/delete`);
    expect(gone.ok()).toBe(true);
  }
});

test('Inner Life reveal survives reload and gates solo and group Character State', { tag: SERIAL }, async ({ page }, info) => {
  const read = async () => (await page.request.get('/api/settings')).json() as Promise<{
    appearance: { themeId: string };
    theme: { mode: string };
    realism: { innerLifeEnabled: boolean; showInnerFeelings: boolean };
  }>;
  const original = await read();
  const { innerLifeEnabled, showInnerFeelings } = original.realism;
  const width = isWide() ? 1440 : 400;
  await page.setViewportSize({ width, height: isWide() ? 900 : 720 });
  const library = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
  const members = library.filter(c => ['Porch Tester', 'Second Guest'].includes(c.name));
  const made = await page.request.post('/api/groups', {
    data: { name: 'Inner Life Review', memberIds: members.map(c => c.id), realism: { enabled: true } },
  });
  expect(made.ok()).toBe(true);
  const { id: groupId } = await made.json() as { id: string };
  const controls = async () => {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    const card = page.getByTestId('porch-life-card');
    return {
      enabled: card.getByRole('switch', { name: 'Inner Life', exact: true }),
      reveal: card.getByRole('switch', { name: 'Show inner feelings', exact: true }),
    };
  };
  try {
    for (const darkMode of [false, true]) {
      const initial = await page.request.post('/api/settings', { data: {
        themeId: 'slate', darkMode, realism: { innerLifeEnabled: false, showInnerFeelings: false },
      } });
      expect(initial.ok()).toBe(true);
      const { enabled, reveal } = await controls();
      await expect(reveal).toBeDisabled();
      await enabled.check();
      await expect.poll(async () => (await read()).realism.innerLifeEnabled).toBe(true);
      await expect(reveal).not.toBeChecked();
      await reveal.check();
      await expect.poll(async () => (await read()).realism.showInnerFeelings).toBe(true);
      await reveal.scrollIntoViewIfNeeded();
      const shot = (name: string) => page.screenshot({
        path: info.outputPath('inner-' + width + '-' + (darkMode ? 'dark-' : 'light-') + name + '.png'),
        animations: 'disabled',
      });
      await shot('settings');
      for (const show of [true, false]) {
        if (!show) {
          const saved = await controls();
          await expect(saved.reveal).toBeChecked();
          await saved.reveal.uncheck();
          await expect.poll(async () => (await read()).realism.showInnerFeelings).toBe(false);
          await expect(saved.enabled).toBeChecked();
        }
        for (const mode of ['solo', 'group']) {
          if (mode === 'solo') await openPorchChat(page);
          else {
            expect((await page.request.post('/api/chat/select-group', { data: { groupId } })).ok()).toBe(true);
            await openRoute(page, '/chat');
            await waitIdle(page);
          }
          await openSidebar(page);
          const panel = sidebarPanel(page).locator('.state-card');
          await expect(panel).toBeVisible();
          const row = panel.locator('details.inner-life');
          await expect(row).toHaveCount(show ? 1 : 0);
          if (show) {
            await expect(row.locator('p')).toBeHidden();
            await row.locator('summary').click();
            await expect(row.locator('p')).toHaveText('No other feelings right now.');
            const arrow = row.locator('.inner-life-chevron');
            await expect(arrow).toBeVisible();
            expect((await arrow.boundingBox())!.height).toBeLessThan(20);
            await row.scrollIntoViewIfNeeded();
            await expect(row).toBeInViewport();
          }
          await shot(mode + (show ? '-shown' : '-hidden'));
        }
      }
    }
  } finally {
    await page.request.post('/api/settings', { data: {
      themeId: original.appearance.themeId, darkMode: original.theme.mode === 'dark',
      realism: { innerLifeEnabled, showInnerFeelings },
    } });
    await page.request.post('/api/groups/' + groupId + '/delete');
  }
});
