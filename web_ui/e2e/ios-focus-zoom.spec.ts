// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// iOS Safari zooms the page when a focused editable renders below 16px.
// On the phone-webkit project this spec uses an iPhone 13 (WebKit, coarse
// pointer) and checks every visible text field on the main screens. The
// desktop-chromium project checks that a mouse still gets the sizes the
// stylesheets set before the touch floor (the composer is 14px).

import { devices, type Page } from '@playwright/test';
import { expect, openRoute, openSettingsTab, test } from './support/fixtures';

const iphone = devices['iPhone 13'];

/** Text-like editables. Matches the floor in src/styles/touch.css. */
const EDITABLE = [
  'input:not([type=checkbox],[type=radio],[type=range],[type=hidden],[type=file],[type=color],[type=button],[type=submit])',
  'textarea',
  'select',
  '[contenteditable]:not([contenteditable=false])',
].join(', ');

const WIDTHS = [320, 375, 390, 430];

type FieldReport = {
  fields: { who: string; font: number; wide: boolean }[];
  viewport: string[];
  overflow: string;
};

async function readFields(page: Page): Promise<FieldReport> {
  return page.evaluate((selector) => {
    const visible = (el: Element) => {
      if (!(el instanceof HTMLElement)) return false;
      if (el.hidden || el.closest('[hidden]')) return false;
      const style = getComputedStyle(el);
      if (style.display === 'none' || style.visibility === 'hidden') return false;
      const shut = el.closest('details:not([open])');
      if (shut && !shut.querySelector(':scope > summary')?.contains(el)) return false;
      const rect = el.getBoundingClientRect();
      // A 1px clip (the visually-hidden theme select) is not a field a
      // person can tap. Everything else with a box counts, including a
      // field scrolled below the fold.
      return rect.width >= 2 && rect.height >= 2;
    };
    const who = (el: HTMLElement) => {
      const label = el.getAttribute('aria-label') || el.getAttribute('placeholder') || el.getAttribute('name') || '';
      const cls = typeof el.className === 'string' ? el.className.trim().split(/\s+/).slice(0, 3).join('.') : '';
      return `<${el.tagName.toLowerCase()}${el.getAttribute('type') ? `[type=${el.getAttribute('type')}]` : ''}${cls ? `.${cls}` : ''}>${label ? ` "${label.slice(0, 40)}"` : ''}`;
    };
    const fields = Array.from(document.querySelectorAll(selector))
      .filter(visible)
      .map((el) => {
        const h = el as HTMLElement;
        const rect = h.getBoundingClientRect();
        return {
          who: who(h),
          font: parseFloat(getComputedStyle(h).fontSize),
          wide: rect.width > window.innerWidth + 1,
        };
      });
    const viewport = Array.from(document.querySelectorAll('meta[name="viewport"]')).map(
      (m) => m.getAttribute('content') ?? '',
    );
    const overflow =
      document.documentElement.scrollWidth <= window.innerWidth
        ? ''
        : `scrollWidth ${document.documentElement.scrollWidth} > innerWidth ${window.innerWidth}`;
    return { fields, viewport, overflow };
  }, EDITABLE);
}

/** Font floor, no zoom-lock viewport, no sideways scroll, fields fit the width. */
async function assertScreen(page: Page, name: string): Promise<number> {
  let seen = 0;
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: 700 });
    await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve(undefined))));
    const report = await readFields(page);
    const small = report.fields.filter((f) => !(f.font >= 16));
    const wide = report.fields.filter((f) => f.wide);
    expect(small, `${name} at ${width}px has a field under 16px`).toEqual([]);
    expect(wide, `${name} at ${width}px has a field wider than the screen`).toEqual([]);
    expect(report.overflow, `${name} scrolls sideways at ${width}px`).toBe('');
    for (const content of report.viewport) {
      expect(content, `${name} viewport meta`).not.toMatch(/maximum-scale/i);
      expect(content, `${name} viewport meta`).not.toMatch(/user-scalable\s*=\s*no/i);
    }
    expect(report.viewport.length, `${name} has a viewport meta`).toBeGreaterThan(0);
    seen = report.fields.length;
  }
  await page.setViewportSize({ width: iphone.viewport.width, height: iphone.viewport.height });
  return seen;
}

test.describe('iOS Safari focus zoom', () => {
  test.skip(({ browserName }) => browserName !== 'webkit', 'WebKit iPhone only');
  test.use({
    userAgent: iphone.userAgent,
    viewport: iphone.viewport,
    deviceScaleFactor: iphone.deviceScaleFactor,
    isMobile: iphone.isMobile,
    hasTouch: iphone.hasTouch,
  });

  test('landscape keeps Send beside the focused composer and portrait restores the tools below', async ({ page }) => {
    await openRoute(page, '/chat');
    const input = page.locator('textarea.composer-input');
    const send = page.getByRole('button', { name: 'Send', exact: true });
    for (const width of [568, 844, 932]) {
      await page.setViewportSize({ width, height: 320 });
      await input.tap();
      await input.fill('Landscape check');
      await expect(input).toBeFocused();
      await expect(send).toBeEnabled();
      // WebKit emulation has no iOS keyboard. Its toolbar can cover the
      // entire row below the caret, so check the actual tap point.
      const box = (await input.boundingBox())!;
      const button = (await send.boundingBox())!;
      const x = button.x + button.width / 2;
      const y = button.y + button.height / 2;
      expect(x).toBeGreaterThan(box.x + box.width);
      expect(button.x + button.width).toBeLessThanOrEqual(width);
      expect(Math.abs(y - (box.y + box.height / 2))).toBeLessThan(2);
      expect(await send.evaluate((el, [x, y]) => el.contains(document.elementFromPoint(x, y)), [x, y])).toBe(true);
      await expect(input).toHaveCSS('font-size', '16px');
    }
    // On the simulator the keyboard left innerHeight at 67px. Auto-grow
    // capped the field at 40% of that height even after sending.
    await input.evaluate((el) => {
      el.style.height = '27px';
    });
    await page.setViewportSize(iphone.viewport);
    const portrait = (await input.boundingBox())!;
    expect(portrait.height).toBeGreaterThanOrEqual(46); // One line plus padding and borders.
    expect((await send.boundingBox())!.y).toBeGreaterThanOrEqual(portrait.y + portrait.height);
  });

  test('editable fields stay at 16px or more and the page does not scroll sideways', async ({ page }) => {
    test.setTimeout(180_000);

    await openRoute(page, '/');
    await expect(page.locator('.app-shell')).toBeVisible();
    expect(
      await page.evaluate(() => matchMedia('(hover: none) and (pointer: coarse)').matches),
      'iPhone 13 WebKit should be a coarse pointer',
    ).toBe(true);
    const home = await assertScreen(page, 'home search');
    expect(home, 'home has a search field').toBeGreaterThan(0);

    await openRoute(page, '/chat');
    await expect(page.locator('textarea.composer-input')).toBeVisible();
    const chat = await assertScreen(page, 'chat composer');
    expect(chat, 'chat has the composer').toBeGreaterThan(0);

    await page.keyboard.press('Control+f');
    await expect(page.locator('input.find-input')).toBeVisible();
    const find = await assertScreen(page, 'chat find');
    expect(find, 'find bar has a field').toBeGreaterThan(0);
    await page.keyboard.press('Escape');

    await openRoute(page, '/settings');
    await expect(page.locator('.settings-tabs')).toBeVisible();
    let settings = 0;
    for (const tab of ['general', 'appearance', 'porch-life', 'generation', 'voice-media', 'backend'] as const) {
      await openSettingsTab(page, tab);
      settings += await assertScreen(page, `settings ${tab}`);
    }
    expect(settings, 'settings has editable fields').toBeGreaterThan(0);

    const characters = (await (await page.request.get('/api/characters')).json()) as { id: string; name: string }[];
    const porch = characters.find((c) => c.name === 'Porch Tester') ?? characters[0];
    await openRoute(page, `/edit/${porch.id}`);
    await expect(page.locator('input, textarea').first()).toBeVisible();
    expect(await assertScreen(page, 'character editor')).toBeGreaterThan(0);

    await openRoute(page, '/create');
    await expect(page.locator('input, textarea').first()).toBeVisible();
    expect(await assertScreen(page, 'create character')).toBeGreaterThan(0);

    await openRoute(page, '/persona');
    await page.getByRole('button', { name: '+ New Persona' }).click();
    await expect(page.getByRole('heading', { name: 'Create Persona' })).toBeVisible();
    expect(await assertScreen(page, 'persona editor')).toBeGreaterThan(0);

    await openRoute(page, '/images');
    await expect(page.getByRole('textbox', { name: 'Prompt' })).toBeVisible();
    expect(await assertScreen(page, 'image studio')).toBeGreaterThan(0);

    const created = (await (await page.request.post('/api/stories', { data: { title: 'Focus Zoom Story' } })).json()) as {
      id: string;
    };
    await openRoute(page, `/stories/${created.id}`);
    await page.getByTestId('studio-menu').click();
    await page.getByRole('menuitem', { name: 'Rename' }).click();
    const dialog = page.getByRole('dialog', { name: 'Rename' });
    await expect(dialog.locator('input, textarea').first()).toBeVisible();
    expect(await assertScreen(page, 'rename dialog')).toBeGreaterThan(0);
  });
});

test.describe('desktop field size is unchanged', () => {
  test.skip(({ browserName }) => browserName !== 'chromium', 'desktop Chromium only');

  test('the composer stays 14px and a settings select stays under 16px', async ({ page }) => {
    await openRoute(page, '/chat');
    await expect(page.locator('textarea.composer-input')).toBeVisible();
    expect(
      await page.evaluate(() => matchMedia('(hover: none) and (pointer: coarse)').matches),
      'a desktop mouse is not a coarse pointer',
    ).toBe(false);
    const composer = await page.locator('textarea.composer-input').evaluate((el) => {
      const reading = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--reading-size')) || 1;
      return { font: parseFloat(getComputedStyle(el).fontSize), reading };
    });
    // Default reading scale is 1, and the stylesheet is calc(14px * scale).
    // The touch floor would lift this to 16px; a mouse must keep 14px.
    expect(composer.reading).toBe(1);
    expect(composer.font).toBe(14);

    const metas = await page.locator('meta[name="viewport"]').evaluateAll((els) =>
      els.map((el) => el.getAttribute('content') ?? ''),
    );
    expect(metas.length).toBeGreaterThan(0);
    for (const content of metas) {
      expect(content).not.toMatch(/maximum-scale/i);
      expect(content).not.toMatch(/user-scalable\s*=\s*no/i);
    }

    await openRoute(page, '/settings');
    await openSettingsTab(page, 'appearance');
    const chatFont = page.getByRole('combobox', { name: 'Chat Font' });
    await expect(chatFont).toBeVisible();
    const chatFontPx = await chatFont.evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    // .setting-row-select is 0.85rem. The touch floor would lift it to 16px.
    expect(chatFontPx).toBeLessThan(16);
    expect(chatFontPx).toBeCloseTo(13.6, 1);
  });
});
