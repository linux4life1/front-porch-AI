// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every spec runs under these guards. A test fails if, at any point, the page
// threw, logged a console error, hit a missing or failing /api endpoint, or
// showed the crash screen — whether or not the spec was looking at that spot.

import { createHash } from 'node:crypto';
import { mkdir, readdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { test as base, expect, type Page, type Request } from '@playwright/test';

export type Problem = string;

/**
 * A browser that died under the test: Playwright's own crash words, or its
 * crash events seen during the test (a closed page alone is not a crash).
 */
const BROWSER_CRASH = /Target crashed|[Pp]age crashed|\[the page or browser crashed\]/;

/** Tests whose page crashed or whose browser disconnected under them. */
const crashedUnder = new Set<string>();

/** The tag a serial group carries so its tests are retried with it. */
export const SERIAL = '@serial';

/** Responses a spec expects (e.g. a deliberately wrong password). */
export type AllowFn = (url: string, status: number) => boolean;

export const CRASH_TEXT = 'Something went wrong on this screen';

/** Error statuses that are the endpoint's normal answer, each with why. */
const KNOWN: { method: string; status: number; path: RegExp; why: string }[] = [
  { method: 'GET', status: 404, path: /^\/api\/image\/expression-pack$/, why: '"no pack running" is a 404 by contract' },
  // The sandboxed test app has no OS keychain; the page shows the store as unavailable.
  { method: 'GET', status: 503, path: /^\/api\/image\/civitai\/credential$/, why: 'no keychain in the test sandbox' },
  // TTS is off in the sandbox; "Read aloud" is answered 503 by contract and
  // the reader shows the reason.
  { method: 'POST', status: 503, path: /^\/api\/stories\/[^/]+\/narrate$/, why: 'TTS is off in the test sandbox' },
  // A send that arrives while a reply is being written is refused with the
  // reason and asked to resend — the product's own protocol (send_gates.dart;
  // sendLine in support/composer.ts resends exactly as told). A 409 here is
  // the host being correct, not a page problem.
  { method: 'POST', status: 409, path: /^\/api\/chat\/send$/, why: 'busy-refusal is a send answer by contract' },
];

type Hooks = { fn: AllowFn; acceptConfirms: boolean };

/**
 * WebKit refuses a fetch that the outgoing page starts while it is being
 * replaced (a reload or goto racing a debounced refresh) and logs it as this
 * console error, which Playwright reports as a page error. The app's own
 * catch still runs; the request never leaves the page.
 */
const WEBKIT_UNLOAD_FETCH = /^Fetch API cannot load \S+\/api\/\S* due to access control checks\./;

function watch(page: Page, problems: Problem[], allow: Hooks) {
  // From a main-frame navigation request until the new document is parsed,
  // or until that request fails and no new document comes.
  let leaving = false;
  const mainNav = (r: Request) => r.isNavigationRequest() && r.frame() === page.mainFrame();
  page.on('request', (r) => {
    if (mainNav(r)) leaving = true;
  });
  page.on('requestfailed', (r) => {
    if (mainNav(r)) leaving = false;
  });
  page.on('domcontentloaded', () => (leaving = false));
  page.on('pageerror', (e) => {
    if (leaving && WEBKIT_UNLOAD_FETCH.test(e.stack ?? '')) return;
    problems.push(`uncaught error: ${e.message}`);
  });
  page.on('console', (m) => {
    if (m.type() !== 'error') return;
    const text = m.text();
    // Network failures are reported (with their URL) by the response hook.
    if (/^Failed to load resource/.test(text)) return;
    problems.push(`console error: ${text}`);
  });
  page.on('response', (r) => {
    const url = r.url();
    if (!url.includes('/api/') || r.status() < 400) return;
    // Avatars fall back (expression → card art → letter) by design; a picture
    // that actually shows broken is caught by brokenImages() instead.
    if (r.request().resourceType() === 'image' && r.status() === 404) return;
    if (KNOWN.some((k) => k.method === r.request().method() && k.status === r.status() && k.path.test(new URL(url).pathname))) return;
    if (allow.fn(url, r.status())) return;
    problems.push(`HTTP ${r.status()} from ${r.request().method()} ${new URL(url).pathname}`);
  });
  page.on('requestfailed', (r) => {
    const url = r.url();
    const why = r.failure()?.errorText ?? '';
    // Navigations and unmounts cancel in-flight reads; that is not a bug.
    if (!url.includes('/api/') || /abort|cancel/i.test(why)) return;
    problems.push(`request failed: ${r.method()} ${new URL(url).pathname} (${why})`);
  });
  // Every confirm() is answered "no" unless a spec opts in, so a sweep can
  // never confirm a delete.
  page.on('dialog', (d) => void (allow.acceptConfirms ? d.accept() : d.dismiss()).catch(() => {}));
  page.on('popup', (p) => void p.close().catch(() => {}));
}

/**
 * FPAI_BUNDLE_DIR=<a `vite build --outDir` folder> serves that web bundle in
 * place of the one baked into the app — iterate on web UI changes against a
 * held app without rebuilding Flutter. /api stays on the real server.
 */
async function serveBundle(page: Page, dir: string) {
  const { readFile } = await import('node:fs/promises');
  const { extname, join, normalize } = await import('node:path');
  const types: Record<string, string> = {
    '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json',
    '.png': 'image/png', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json',
    '.woff2': 'font/woff2', '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg',
  };
  await page.route(
    (url) => !url.pathname.startsWith('/api/'),
    async (route) => {
      const rel = normalize(decodeURIComponent(new URL(route.request().url()).pathname)).replace(/^[/\\]+/, '');
      for (const file of [join(dir, rel), join(dir, 'index.html')]) {
        try {
          const body = await readFile(file);
          return route.fulfill({ body, contentType: types[extname(file)] ?? 'application/octet-stream' });
        } catch {
          // fall through to the SPA shell
        }
      }
      return route.continue();
    },
  );
}

export const test = base.extend<{
  trackCreatedVoice: (id: string) => void;
  createVoiceCharacter: (data: Record<string, unknown>) => Promise<string>;
  crashRetry: void;
  problems: Problem[];
  allowHttp: (fn: AllowFn) => void;
  acceptConfirms: (on: boolean) => void;
}>({
  // Tear down the characters first so a failed real-model journey can
  // release its own voice even when it stopped before testing Delete.
  trackCreatedVoice: async ({ page }, use) => {
    const ids = new Set<string>();
    try {
      await use((id) => ids.add(id));
    } finally {
      if (ids.size) {
        const url = '/api/voice/creator/library';
        const result = await page.request.post(url, { data: { action: 'list' } });
        expect(result.ok()).toBeTruthy();
        const { voices } = await result.json() as { voices: { id: string }[] };
        for (const { id } of voices) {
          if (ids.has(id)) expect((await page.request.post(url, { data: { action: 'delete', id } })).ok()).toBeTruthy();
        }
      }
    }
  },
  createVoiceCharacter: async ({ page, trackCreatedVoice: _trackCreatedVoice }, use) => {
    const ids: string[] = [];
    try {
      await use(async (data) => {
        const created = await page.request.post('/api/characters/create', { data });
        expect(created.ok()).toBeTruthy();
        const { id } = await created.json() as { id: string };
        ids.push(id);
        return id;
      });
    } finally {
      for (const id of ids) {
        const gone = await page.request.post('/api/characters/' + encodeURIComponent(id) + '/delete');
        expect(gone.ok()).toBeTruthy();
      }
    }
  },
  // The phone project gets one retry on CI (playwright.config.ts) for one
  // reason only: WebKit on the Linux runner crashes now and then. A retry
  // after any other failure fails at once with the first try's error, and a
  // pass after a crash is put on the run's page as a warning.
  crashRetry: [
    async ({}, use, testInfo) => {
      // Kept per project and per group. A serial group (tagged SERIAL) is
      // retried whole, its other tests judged by the failure that caused
      // it; any other test retried without a failure of its own (an afterAll
      // hook failed) is refused. Only the first error is kept, with the crash
      // events seen: a page closed after a timeout is not a crash.
      const group = createHash('sha1').update(testInfo.titlePath.slice(0, -1).join(' › ')).digest('hex').slice(0, 12);
      const dir = join(testInfo.project.outputDir, 'first-tries', testInfo.project.name, group);
      const note = join(dir, `${testInfo.testId}.txt`);
      let crashed = false;
      if (testInfo.retry > 0) {
        const own = (await readFile(note, 'utf8').catch(() => '')).trim();
        const groupNotes = async () =>
          (await Promise.all((await readdir(dir).catch(() => [])).map((f) => readFile(join(dir, f), 'utf8')))).join('\n');
        const first = own || (testInfo.tags.includes(SERIAL) ? await groupNotes() : '');
        if (!BROWSER_CRASH.test(first)) {
          throw new Error(`retried only after a browser crash; the first try failed with: ${first || '(no error recorded)'}`);
        }
        crashed = BROWSER_CRASH.test(own);
      }
      await use();
      if (testInfo.retry === 0 && testInfo.status !== testInfo.expectedStatus) {
        await mkdir(dir, { recursive: true });
        const events = crashedUnder.has(testInfo.testId) ? '\n[the page or browser crashed]' : '';
        await writeFile(note, (testInfo.error?.message ?? '') + events);
      } else if (crashed && testInfo.status === testInfo.expectedStatus) {
        const name = `${testInfo.titlePath.slice(1).join(' › ')} [${testInfo.project.name}]`;
        console.log(`::warning title=Browser crash::${name} passed on a second try after the browser crashed`);
      }
    },
    { auto: true },
  ],
  problems: [
    async ({ page }, use, testInfo) => {
      if (process.env.FPAI_BUNDLE_DIR) await serveBundle(page, process.env.FPAI_BUNDLE_DIR);
      const problems: Problem[] = [];
      const allow: Hooks = { fn: () => false, acceptConfirms: false };
      (page as Page & { __hooks?: Hooks }).__hooks = allow;
      watch(page, problems, allow);
      // Evidence for crashRetry: the page crashed, or the browser went away.
      const died = () => crashedUnder.add(testInfo.testId);
      const browser = page.context().browser();
      page.on('crash', died);
      browser?.on('disconnected', died);
      await use(problems);
      browser?.off('disconnected', died);
      if (await page.getByText(CRASH_TEXT).isVisible().catch(() => false)) {
        problems.push(`crash screen visible at the end of the test (${page.url()})`);
      }
      if (problems.length) {
        await testInfo.attach('problems', { body: problems.join('\n'), contentType: 'text/plain' });
      }
      expect(problems, 'page problems while the test ran').toEqual([]);
    },
    { auto: true },
  ],
  allowHttp: async ({ page, problems: _ }, use) => {
    await use((fn) => {
      (page as Page & { __hooks?: Hooks }).__hooks!.fn = fn;
    });
  },
  acceptConfirms: async ({ page, problems: _ }, use) => {
    await use((on) => {
      (page as Page & { __hooks?: Hooks }).__hooks!.acceptConfirms = on;
    });
  },
});

export { expect };

/** Go to a hash route and wait for its first data load to finish. */
export async function openRoute(page: Page, route: string) {
  await page.goto(`/#${route}`);
  await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => {});
}

/**
 * Settings shows one tab at a time (the desktop's layout, PR 7a): open a
 * section's tab before querying the controls inside it. `openRoute(page,
 * '/settings')` lands on General; everything else is unmounted until its
 * tab is clicked.
 */
export async function openSettingsTab(
  page: Page,
  tab: 'general' | 'appearance' | 'porch-life' | 'generation' | 'voice-media' | 'backend',
) {
  await page.click(`.settings-tabs button[role="tab"][data-tab="${tab}"]`);
  await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => {});
}
