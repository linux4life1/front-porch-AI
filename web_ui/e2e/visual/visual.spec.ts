// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Web screenshot goldens (T3 of the golden system): the key PWA screens,
// compared pixel for pixel against the committed baselines in `_goldens/`.
//
// Why this tier exists: the Flutter pixel goldens (T2, test/golden/) render
// widgets through the Flutter harness and cannot see the PWA at all. Desktop
// and web drift is the product law's core risk — every control the desktop has
// must be in the same place in web_ui/ — and until now nothing compared the
// real React screens a person uses. This is that comparison.
//
// Baselines are authored on CI only (.github/workflows/update-goldens.yml,
// ubuntu-24.04 — the image ci.yml's web-e2e desktop-chromium job renders on).
// Regenerating them on a dev machine produces different anti-aliasing and
// never matches.
//
// ── Determinism ────────────────────────────────────────────────────────────
// A pixel golden is only worth having if it is stable. Three things move here,
// and every mask below exists for one of them. A new test in this file has to
// respect all three.
//
// 1. SERVER STATE LEFT BY OTHER SPECS. Playwright orders spec files
//    alphabetically and `visual/` sorts after every top-level spec, so this
//    file runs LAST in the desktop-chromium job — after ~57 specs that share
//    one app and one database. journeys and composer409 send lines into both
//    seeded characters' chats, and sweep keeps a "Sweep Group" for the whole
//    job (the library page grows a "Group chats" section only when a group
//    exists). The baseline job runs this file ALONE. `prepare()` therefore
//    puts the server back into the state globalSetup seeds — every group
//    deleted, plus one character of this file's own — so both jobs render the
//    same library and the same chat.
//
//    Browser state does NOT leak: Playwright gives every test a fresh context,
//    so localStorage (sort order, grid width, sidebar width, composer drafts)
//    and all page-level React state start clean. Only the server is shared.
//
// 2. THINGS THAT DEPEND ON THE CLOCK OR THE HOST. Two are outright
//    cross-day flakes and must stay masked:
//      - the chat sidebar's `.state-time` block renders the story calendar's
//        weekday, which is anchored to today's real date (a baseline authored
//        on one day and compared on the next would differ on a value nobody
//        changed), and its weather chip, which is seeded from
//        DateTime.now().millisecondsSinceEpoch — effectively random per
//        session;
//      - the Image Studio's recent-picture stamps (`recentStamp`) render a
//        wall-clock time, and its kept-folder note renders an absolute host
//        path under this run's random sandbox directory.
//    Also masked: generated art (card avatars, chat images, studio pictures),
//    the 💬 message count on a card another spec has been chatting in, the
//    library avatar tile (a server-side probe race decides between a flat
//    colour block and a letter on the first vs a later list call), the
//    absence banner's relative-time phrase, and the host-dependent
//    reclaim-disk card.
//
// 3. ANIMATION. `animations: 'disabled'` fast-forwards finite CSS animations
//    and cancels infinite ones to their initial state, so `.spinner`, the mood
//    ring and the need-throb rows settle. It does NOT touch a
//    requestAnimationFrame loop, so the chat's canvas scene layers are masked
//    rather than relied on (they are unmounted on a scene-less chat, which
//    this one is — the mask is insurance, not the plan).
//
// What is deliberately NOT masked: bubble text, layout, the chrome around a
// transcript, the settings forms and the studio desk. Those are what a golden
// is for, and they are deterministic for the same inputs.

import { expect, openRoute, openSettingsTab, test } from '../support/fixtures';
import { sendLine, waitSendable } from '../support/composer';
import type { Locator, Page } from '@playwright/test';

/** The one snapshot policy every test in this file uses. */
const SHOT = { animations: 'disabled', caret: 'hide', maxDiffPixelRatio: 0.01 } as const;

/**
 * The character this file owns. globalSetup's two cards cannot carry the chat
 * screens: journeys and composer409 open both of their chats and leave
 * messages in them, and the library card shows how many. This one is created
 * here and only ever sent a line by the test below, so its transcript is the
 * same in the baseline job and in the comparison job.
 */
const GOLDEN = 'Visual Golden';

type Character = { id: string | number; name: string };
type Groups = { groups?: { id: string; name: string }[] };

let prepared: Promise<void> | null = null;

/**
 * Put the server into the state this file's baselines were authored against,
 * once per run: no group chats, and one card of this file's own. Every test
 * awaits it; the first to arrive does the work and the rest wait for it.
 */
async function prepare(page: Page) {
  prepared ??= (async () => {
    const groups = ((await (await page.request.get('/api/groups')).json()) as Groups).groups ?? [];
    for (const g of groups) {
      const gone = await page.request.post(`/api/groups/${encodeURIComponent(g.id)}/delete`);
      expect(gone.ok(), `delete the leftover group "${g.name}": ${gone.status()}`).toBe(true);
    }
    const chars = ((await (await page.request.get('/api/characters')).json()) as Character[]);
    if (!chars.some((c) => c.name === GOLDEN)) {
      const made = await page.request.post('/api/characters/create', {
        data: {
          name: GOLDEN,
          description: 'Exists only to be screenshotted by the web visual goldens.',
          firstMessage: 'The porch light is on. Sit where you like.',
        },
      });
      expect(made.ok(), `create ${GOLDEN}: ${made.status()}`).toBe(true);
    }
  })();
  await prepared;
}

/** Open this file's own chat, and wait for the host to finish whatever it is doing. */
async function openGoldenChat(page: Page) {
  await prepare(page);
  const chars = ((await (await page.request.get('/api/characters')).json()) as Character[]);
  const golden = chars.find((c) => c.name === GOLDEN)!;
  const selected = await page.request.post('/api/chat/select', { data: { characterId: golden.id } });
  expect(selected.ok(), `select ${GOLDEN}'s chat: ${selected.status()}`).toBe(true);
  await openRoute(page, '/chat');
  await expect(page.locator('.chat-title')).toContainText(GOLDEN);
  await waitSendable(page);
}

/**
 * The chat screens' masks. See header notes 2 and 3: the story clock and its
 * weather (today's date, epoch-seeded), the avatar race, generated art, the
 * engine-derived chips and needs row, and the canvas scene layers.
 */
function chatMasks(page: Page): Locator[] {
  return [
    // Story calendar weekday (anchored to today's real date) + epoch-seeded weather.
    page.locator('.state-time, .state-time-when, .state-time-line, .state-time-nudges'),
    // SmartImg tries the expression endpoint, then the card avatar, then the
    // letter — three renders for one chat, and a post-mount check can show a
    // broken frame first.
    page.locator('.chat-header-avatar, .chat-stack-avatar, .msg-avatar'),
    // Infinite mood ring, and the need rows that throb with engine values.
    page.locator('[data-testid="mood-portrait"], .mood-portrait'),
    page.locator('.stat.need-low, .stat.need-critical, .need-badge'),
    // Chips can carry "⏱ {timePassed}", a clock-derived value.
    page.locator('.chips-row, .chips-row-compact, .chips-row-mobile'),
    page.locator('.needs-bar, .needs-bar.compact, .needs-bar.mobile'),
    // "It's been {phrase}" — a relative-time phrase from the absence tracker.
    page.locator('.absence-banner, .absence-banner-title, .absence-banner-recap'),
    // Live token counts and a percentage bar; only mounted mid-generation,
    // which waitSendable rules out. Insurance against a streaming frame.
    page.locator('.bubble.ai.gen-status, .gen-status-track, .gen-status-fill'),
    page.locator('.chat-image'),
    page.locator('.portrait-dots'),
    // requestAnimationFrame scene layers — animations:'disabled' does not stop them.
    page.locator('canvas'),
  ];
}

test.describe('web screenshot goldens', () => {
  test('library: the character grid', async ({ page }) => {
    await prepare(page);
    await openRoute(page, '/');
    await expect(page.locator('.lib-card').filter({ hasText: 'Porch Tester' })).toBeVisible();
    await expect(page.locator('.lib-card').filter({ hasText: GOLDEN })).toBeVisible();
    // A pointer parked over a card catches it half-lifted (:hover translates
    // it and fades the ⋮ button in), and the shot is of the whole page.
    await page.mouse.move(0, 0);
    await expect(page).toHaveScreenshot('library-grid.png', {
      ...SHOT,
      mask: [
        // The whole avatar tile: the server's placeholder-portrait probe has
        // not resolved on the first list call, so the same library paints a
        // flat colour block now and a letter on the next call.
        page.locator('.lib-art'),
        // 💬 N — counts messages every other spec has sent.
        page.locator('.lib-msgs'),
        page.locator('.spinner, .lib-load-more, .sel-count'),
      ],
    });
  });

  test('chat: header and opening greeting', async ({ page }) => {
    await openGoldenChat(page);
    // The greeting is this character's firstMessage, so the transcript is one
    // bubble and nothing a previous spec left behind.
    await expect(page.locator('.bubble.ai').first()).toBeVisible();
    await page.mouse.move(0, 0);
    await expect(page).toHaveScreenshot('chat-greeting.png', { ...SHOT, mask: chatMasks(page) });
  });

  test('chat: a sent line and its reply', async ({ page }) => {
    await openGoldenChat(page);
    // The stand-in backend answers with a fixed line (browser_test.dart's
    // FPAI_REPLY), so the reply text is the same in both jobs. waitSendable
    // runs inside sendLine and again after it: the shot must catch a finished
    // turn, not a streaming bubble.
    await sendLine(page, 'A line the goldens send.');
    await waitSendable(page);
    // waitSendable proves the HOST is idle, not that the page has caught up:
    // the realism eval overlay (.proc-overlay) outlives the send, and the
    // baseline authored by run 47635008409 was shot inside it — reply row
    // missing, "Evaluating relationship, mood & scene state" card on screen.
    // Wait for the overlay to clear and the reply row to land before shooting.
    await expect(page.locator('.proc-overlay')).toHaveCount(0, { timeout: 30_000 });
    await expect(page.locator('.msg-row').last().locator('.bubble.ai')).toBeVisible();
    // Chips and Manual Reprocess land after the reply row. Run 51251013204
    // shot chat-transcript.png while the reply bubble was visible and the
    // chip rows were still missing, so the masked baseline cannot be compared
    // until those rows are on screen.
    await expect(page.locator('.msg-row').last().locator('.chips-row')).toHaveCount(2);
    await expect(page.getByRole('button', { name: 'Manual Reprocess' })).toBeVisible();
    await page.mouse.move(0, 0);
    await expect(page).toHaveScreenshot('chat-transcript.png', { ...SHOT, mask: chatMasks(page) });
  });

  test('composer: a typed line', async ({ page }) => {
    await openGoldenChat(page);
    const box = page.locator('textarea.composer-input');
    await expect(box).toBeEditable();
    await box.fill('Where is my coat?');
    await expect(box).toHaveValue('Where is my coat?');
    // Element-scoped: the composer is the surface, and the transcript behind
    // it is covered by the two tests above. The typed text is the point, so
    // the box itself is not masked.
    await expect(page.locator('.chat-input')).toHaveScreenshot('composer-typed.png', {
      ...SHOT,
      mask: [
        page.locator('.composer-photo-chip'),
        page.locator('.slash-cheatsheet'),
        page.locator('.send-held-banner'),
        page.locator('[data-testid="composer-api-hint"]'),
        page.locator('.icon-btn.mic.recording'),
      ],
    });
  });

  test('settings: General', async ({ page }) => {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'general');
    await expect(page.locator('.settings-section[data-section="general"]')).toBeVisible();
    await expect(page).toHaveScreenshot('settings-general.png', {
      ...SHOT,
      // Byte counts from this host's disk, shown only when legacy data exists.
      mask: [page.locator('[data-testid="reclaim-disk-card"]')],
    });
  });

  test('settings: Appearance', async ({ page }) => {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'appearance');
    await expect(page.locator('.settings-section[data-section="appearance"]')).toBeVisible();
    await expect(page).toHaveScreenshot('settings-appearance.png', {
      ...SHOT,
      mask: [page.locator('[data-testid="reclaim-disk-card"]')],
    });
  });

  test('settings: Porch Life', async ({ page }) => {
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'porch-life');
    await expect(page.locator('.settings-section[data-section="porch-life"]')).toBeVisible();
    await expect(page).toHaveScreenshot('settings-porch-life.png', {
      ...SHOT,
      mask: [page.locator('[data-testid="reclaim-disk-card"]')],
    });
  });

  test('studio: the image studio', async ({ page }) => {
    await openRoute(page, '/images');
    // Two independent loads race here: ImageGen renders nothing until
    // GET /api/image/config resolves, and the recent shelf nothing until
    // GET /api/image/recent does. Waiting for the desk alone can still catch
    // the page before the shelf has arrived, so settle the network as well —
    // a shot of a half-loaded studio is a baseline that never reproduces.
    await expect(page.locator('.studio-desk')).toBeVisible();
    await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => {});
    await page.mouse.move(0, 0);
    await expect(page).toHaveScreenshot('image-studio.png', {
      ...SHOT,
      mask: [
        // recentStamp() renders a wall-clock time on every thumbnail and on
        // the shown picture's source line.
        page.locator('.fp-recent-cap, [data-testid="studio-source-line"], .fp-source-line'),
        // Counts that move as pictures are made, and the kept-folder note,
        // which is an absolute path under this run's random sandbox directory.
        page.locator('.fp-recent-count, .fp-recent-head strong, .fp-recent-note'),
        // Generated art, and an indeterminate <progress> Chromium animates forever.
        page.locator('.fp-shown img, .fp-recent-thumb img, .image-result img'),
        page.locator('progress[aria-label="Generation progress"]'),
        // The whole right-hand connection rail. It is a pure function of the
        // SERVER-side backend configuration, which the ~57 specs ahead of this
        // one mutate (run 47633216980's diff was entirely inside it: the
        // selected host pill, the URL, the billing line, the key box and its
        // placeholder, and the "add a key" ready line all differed because an
        // earlier spec had pointed the backend at xAI), and the URL carries the
        // stand-in backend's EPHEMERAL port, which is different on every boot.
        // The desk itself — the studio proper — stays fully compared; the diff
        // image proved nothing else on the page moves.
        page.locator('.fp-desk-remote'),
      ],
    });
  });
});
// Real host-wide picker, persisted theme and actual wide and phone layouts.
// Capture the same library/chat in both modes and a Porch before-image.
test('Aero optional chrome: library, chat and picker on wide and phone', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  await prepare(page);
  // The full browser suite has already played chats on the two globalSetup
  // cards, and its edit journey leaves a tag on Porch Tester. Neither is
  // present in the visual-only baseline. Reset just those synthetic cards'
  // visible library state through the real API; never touch Visual Golden's
  // saved transcript. In particular, a tag adds a line and changes the height
  // of the entire grid row at phone width, which masking cannot stabilize.
  await openGoldenChat(page);
  const active = await (await page.request.get('/api/chat/state')).json() as {
    character?: { id: string; name: string }; sessionId?: string;
  };
  expect(active.character?.name).toBe(GOLDEN);
  expect(active.sessionId).toBeTruthy();
  type LibraryFixture = Character & { tags: string[]; messageCount: number; title: string };
  const library = async (): Promise<LibraryFixture[]> => {
    const res = await page.request.get('/api/characters');
    expect(res.ok()).toBe(true);
    return res.json();
  };
  const cards = await library();
  const fixtures: { card: LibraryFixture; sessionIds: string[] }[] = [];
  for (const [name, description] of [
    ['Porch Tester', 'Exists only inside the web UI browser E2E.'],
    ['Second Guest', 'A second card so library, picker and switch flows have a choice.'],
  ]) {
    const matches = cards.filter((c) => c.name === name);
    expect(matches).toHaveLength(1);
    const card = matches[0];
    expect(String(card.id)).not.toBe(String(active.character?.id));
    const detailRes = await page.request.get(`/api/characters/${encodeURIComponent(card.id)}/detail`);
    expect(detailRes.ok()).toBe(true);
    const detail = await detailRes.json() as { name: string; description: string };
    expect(detail.name).toBe(name);
    expect(detail.description).toBe(description);
    expect(card.title).toBe('');
    const listed = await page.request.get(`/api/chat/sessions?characterId=${encodeURIComponent(card.id)}`);
    expect(listed.ok()).toBe(true);
    const rows = await listed.json() as { sessions: { id: string }[] };
    const sessionIds = rows.sessions.map((row) => row.id);
    expect(sessionIds).not.toContain(active.sessionId);
    fixtures.push({ card, sessionIds });
  }
  // Verify both fixture identities before making either change.
  for (const { card, sessionIds } of fixtures) {
    if (card.tags.length > 0) {
      const updated = await page.request.post(`/api/characters/${encodeURIComponent(card.id)}`, {
        data: { tags: [] },
      });
      expect(updated.ok()).toBe(true);
    }
    for (const sessionId of sessionIds) {
      const removed = await page.request.post('/api/chat/session', {
        data: { action: 'delete', sessionId, startReplacement: false },
      });
      expect(removed.ok()).toBe(true);
    }
    const remaining = await page.request.get(`/api/chat/sessions?characterId=${encodeURIComponent(card.id)}`);
    expect(remaining.ok()).toBe(true);
    expect(((await remaining.json()) as { sessions: unknown[] }).sessions).toEqual([]);
  }
  await expect.poll(async () => (await library())
    .filter((card) => fixtures.some((f) => f.card.id === card.id))
    .map((card) => ({ name: card.name, messageCount: card.messageCount, tags: card.tags }))
    .sort((a, b) => a.name.localeCompare(b.name)),
  ).toEqual([
    { name: 'Porch Tester', messageCount: 0, tags: [] },
    { name: 'Second Guest', messageCount: 0, tags: [] },
  ]);
  const afterReset = await (await page.request.get('/api/chat/state')).json() as typeof active;
  expect(afterReset.character).toEqual(active.character);
  expect(afterReset.sessionId).toBe(active.sessionId);
  type ThemeState = { appearance: { themeId: string; accent: string | null; chatColors: { userText: string; aiText: string } }; theme: { mode: string; chrome?: string } };
  const read = async (): Promise<ThemeState> => (await page.request.get('/api/settings')).json();
  const old = await read();
  const set = async (themeId: string, darkMode: boolean) => {
    expect((await page.request.post('/api/settings', { data: { themeId, darkMode, accent: '' } })).ok()).toBe(true);
  };
  const shot = async (name: string, mask: Locator[]) => {
    await page.mouse.move(0, 0);
    if (testInfo.config.updateSnapshots === 'all') {
      await page.screenshot({ path: testInfo.snapshotPath(`aero-proof-${name}.png`), animations: 'disabled', caret: 'hide' });
    }
    await expect(page).toHaveScreenshot(`aero-${name}.png`, { ...SHOT, mask });
  };
  const libraryMasks = () => [page.locator('.lib-art, .lib-msgs, .spinner, .lib-load-more, .sel-count')];
  try {
    await set('porch', true);
    await openRoute(page, '/');
    await expect(page.locator('.lib-card').filter({ hasText: GOLDEN })).toBeVisible();
    await shot('porch-library-wide', libraryMasks());
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'appearance');
    const card = page.getByRole('radio', { name: 'Aero theme' });
    await expect(card).toBeVisible();
    await card.click();
    await expect.poll(async () => (await read()).appearance.themeId).toBe('aero');
    await expect(page.locator('html')).toHaveAttribute('data-theme-chrome', 'aero');
    await page.reload();
    await openSettingsTab(page, 'appearance');
    await expect(card).toHaveAttribute('aria-checked', 'true');
    await card.scrollIntoViewIfNeeded();
    await shot('picker-wide', []);
    for (const mode of ['dark', 'light'] as const) {
      await set('aero', mode === 'dark');
      for (const viewport of ['wide', 'phone'] as const) {
        await page.setViewportSize(viewport === 'wide' ? { width: 1440, height: 900 } : { width: 390, height: 844 });
        await openRoute(page, '/');
        await expect(page.locator('html')).toHaveAttribute('data-theme', mode);
        await expect(page.locator('html')).toHaveAttribute('data-theme-chrome', 'aero');
        await expect(page.locator('.lib-card').filter({ hasText: GOLDEN })).toBeVisible();
        const sky = await page.locator('.app-shell').evaluate((el) => getComputedStyle(el).backgroundImage);
        expect(sky).toContain('data:image/svg+xml');
        expect(sky).toContain('linear-gradient');
        await shot(`library-${mode}-${viewport}`, libraryMasks());
        if (mode === 'dark') {
          await page.getByTitle('New Folder', { exact: true }).click();
          const modal = page.locator('.modal').filter({ hasText: 'New folder' });
          await expect(modal).toBeVisible();
          await expect.poll(() => modal.evaluate((el) => getComputedStyle(el).backdropFilter)).toContain('blur');
          await modal.locator('input').fill('Moonlit archive');
          await shot(`folder-dialog-${viewport}`, libraryMasks());
          await modal.getByRole('button', { name: 'Cancel' }).click();
        }
        await openGoldenChat(page);
        await expect(page.locator('html')).toHaveAttribute('data-theme-chrome', 'aero');
        // An unpinned light Aero user bubble is pale blue, not the legacy
        // white-ink blue bubble. Compare actual browser paint to native wire.
        const ink = (await read()).appearance.chatColors;
        for (const side of ['user', 'ai'] as const) {
          const expected = await page.evaluate((hex) => {
            const sample = document.createElement('span');
            sample.style.color = hex;
            document.body.appendChild(sample);
            const color = getComputedStyle(sample).color;
            sample.remove();
            return color;
          }, side === 'user' ? ink.userText : ink.aiText);
          await expect.poll(() => page.locator(`.bubble.${side}`).first().evaluate((el) => getComputedStyle(el).color)).toBe(expected);
        }
        await shot(`chat-${mode}-${viewport}`, chatMasks(page));
      }
    }
    await page.setViewportSize({ width: 390, height: 844 });
    await openRoute(page, '/settings');
    await openSettingsTab(page, 'appearance');
    await expect(card).toHaveAttribute('aria-checked', 'true');
    await card.scrollIntoViewIfNeeded();
    await shot('picker-light-phone', []);
  } finally {
    expect((await page.request.post('/api/settings', { data: {
      themeId: old.appearance.themeId, darkMode: old.theme.mode === 'dark', accent: old.appearance.accent ?? '',
    } })).ok()).toBe(true);
  }
});
