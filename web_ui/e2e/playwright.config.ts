// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Browser suite for the web UI. Normally launched by the Flutter host
// (integration_test/web_ui/browser_test.dart), which boots the real app on a
// sandboxed library and passes the server URL + login in the environment.
// To aim it at an already-running app instead:
//   FPAI_BASE_URL=http://127.0.0.1:8085 FPAI_USER=… FPAI_PASSWORD=… npm run e2e

import { defineConfig, devices } from '@playwright/test';
import { fileURLToPath } from 'node:url';

const baseURL = process.env.FPAI_BASE_URL;
if (!baseURL) throw new Error('FPAI_BASE_URL is not set — see e2e/playwright.config.ts');

export default defineConfig({
  testDir: '.',
  outputDir: './results',
  timeout: 90_000,
  expect: { timeout: 15_000 },
  // One app, one chat engine: specs share server state, so run them in order.
  workers: 1,
  fullyParallel: false,
  retries: 0,
  reporter: [['list'], ['html', { outputFolder: './report', open: 'never' }]],
  globalSetup: './support/globalSetup.ts',
  // Web screenshot goldens (e2e/visual/) land in `_goldens/`, not in
  // Playwright's default `<spec>-snapshots/` directory.
  //
  // .github/workflows/pr-rules.yml decides whether an added image is allowed
  // in the repo by substring: a path is "at home" when it contains `/_goldens/`
  // or `/goldens/`, or starts with assets/, docs/screenshots/, docs/assets/
  // images/, web_ui/public/ or a platform directory. Anything else added by a
  // PR fails the rules check without the `approved-images` label. The default
  // template would put the baselines at `web_ui/e2e/visual/visual.spec.ts-
  // snapshots/*.png`, which matches none of those, so every regeneration would
  // trip it. `_goldens/` is the same directory name the Flutter pixel goldens
  // use (test/golden/**/_goldens/), which test-integrity.yml already treats as
  // golden territory and pr-rules.yml already allows.
  //
  // Tokens (playwright 1.63, workerProcessEntry.js _applyPathTemplate):
  // {snapshotDir} is the absolute testDir, {testFileDir} the spec's directory
  // relative to it (`visual`), {arg} the sanitized snapshot name, {ext} `.png`.
  // {projectName} keeps the two projects from ever sharing a filename; today
  // only desktop-chromium runs these (phone-webkit testIgnores them below), so
  // every committed baseline carries that suffix.
  snapshotPathTemplate: '{snapshotDir}/{testFileDir}/_goldens/{arg}{-projectName}{ext}',
  use: {
    baseURL,
    storageState: fileURLToPath(new URL('./.auth/state.json', import.meta.url)),
    trace: 'retain-on-failure',
    // The PWA's service worker would answer bundle requests itself.
    serviceWorkers: process.env.FPAI_BUNDLE_DIR ? 'block' : 'allow',
    screenshot: 'only-on-failure',
  },
  projects: [
    // WebKit on the Linux CI runner crashes now and then partway through a
    // run ("Target crashed"), on a different screen each time, Rawhide's own
    // runs included. A test whose browser died runs once more in a fresh
    // one. The retry is for that only: support/fixtures.ts fails it at once
    // when the first try failed for any other reason, and a pass after a
    // crash shows as a warning on the run.
    {
      name: 'phone-webkit',
      retries: process.env.CI ? 1 : 0,
      // The web screenshot goldens run in desktop-chromium only. WebKit's
      // screenshot rasterization is the least reproducible of the three
      // engines (and this project is already the one that crashes on the Linux
      // runner, which is why it carries the retry above); comparing its pixels
      // against a Chromium-authored baseline would fail on rendering, not on
      // the UI. The visual specs are still type-checked and linted here, and
      // still run locally under `--project phone-webkit` for anyone who wants
      // to see a WebKit render — they just never assert against a baseline in
      // CI. Everything else in this project is unchanged.
      testIgnore: ['**/visual/**'],
      use: { ...devices['iPhone 15'] },
    },
    {
      name: 'desktop-chromium',
      use: {
        ...devices['Desktop Chrome'],
        viewport: { width: 1280, height: 860 },
        // A test-served bundle (FPAI_BUNDLE_DIR) trips Chrome's local-network
        // check on the loopback WebSocket; the app-served bundle does not.
        launchOptions: process.env.FPAI_BUNDLE_DIR
          ? { args: ['--disable-features=LocalNetworkAccessChecks'] }
          : {},
      },
    },
  ],
});
