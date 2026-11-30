// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Receipt pills seek the transcript on every web surface that prints one:
// the Growth timeline panel and the Journal diary, from the page-level jump
// the chat page owns. The desktop app threads the same callback through both
// panels and its sidebar line; the line's twin is guarded in
// ChatSidebar.boonsBogies.test.tsx and the shared ring card in
// BogeyLinkLine.test.tsx.
//
// Proven red: drop `onJumpToMessage` from GrowthPanel's ringCard or
// JournalPanel's cardRow and the pill renders disabled, so the first
// expectation that it is an enabled button fails; drop the click handler and
// the click records nothing.

import { act } from 'react-dom/test-utils';
import { createRoot, type Root } from 'react-dom/client';
import { createElement } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const growth = {
  name: 'Mira Vale',
  ownerId: 'mira',
  passRunning: false,
  // An ordinary ring: the web Growth timeline shows only those, since boons
  // and bogies moved to the Character State line (maintainer, 2026-11-23).
  rings: [
    {
      id: 'g1',
      content: 'keeps her side of a bargain',
      category: 'habit',
      tier: 'developing',
      strength: 0.6,
      pinned: false,
      retired: false,
      receipts: [7, 41],
    },
  ],
};

const diary = {
  name: 'Mira Vale',
  ownerId: 'mira',
  passRunning: false,
  cards: [
    {
      id: 'j1',
      content: 'She remembered the hall table.',
      category: 'moment',
      pinned: false,
      heat: 0.8,
      storyDay: 3,
      receipts: [4, 9],
    },
  ],
};

vi.mock('../api/client', () => ({
  ApiError: class ApiError extends Error {},
  api: {
    get: (url: string) =>
      url.startsWith('/api/chat/tools/growth')
        ? Promise.resolve(growth)
        : url.startsWith('/api/chat/tools/journal')
          ? Promise.resolve(diary)
          : new Promise(() => {}),
    post: () => new Promise(() => {}),
  },
}));

const { GrowthPanel } = await import('./GrowthPanel');
const { JournalPanel } = await import('./JournalPanel');

let container: HTMLDivElement;
let root: Root;

beforeEach(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  container = document.createElement('div');
  document.body.appendChild(container);
  root = createRoot(container);
});
afterEach(() => {
  act(() => root.unmount());
  container.remove();
});

/** Render one panel and hand back its receipt pills, in document order. */
async function pills(
  node: Parameters<Root['render']>[0],
): Promise<HTMLButtonElement[]> {
  await act(async () => {
    root.render(node);
    await Promise.resolve();
    await Promise.resolve();
  });
  return [...container.querySelectorAll<HTMLButtonElement>('.growth-receipt')];
}

describe('a receipt pill seeks the transcript', () => {
  it('on the Growth timeline, with the stored 0-based position', async () => {
    const jumps: number[] = [];
    const els = await pills(
      createElement(GrowthPanel, {
        focusedId: 'mira',
        reloadKey: 1,
        onJumpToMessage: (i: number) => jumps.push(i),
      }),
    );
    expect(els.map((p) => p.textContent)).toEqual(['#8', '#42']);
    expect(els.every((p) => !p.disabled)).toBe(true);
    await act(async () => els[1].click());
    expect(jumps).toEqual([41]);
  });

  it('on the Journal diary, where the pill says "From message #N"', async () => {
    const jumps: number[] = [];
    const els = await pills(
      createElement(JournalPanel, {
        focusedId: 'mira',
        reloadKey: 1,
        onJumpToMessage: (i: number) => jumps.push(i),
      }),
    );
    expect(els.map((p) => p.textContent)).toEqual(['#5', '#10']);
    expect(els.every((p) => !p.disabled)).toBe(true);
    await act(async () => els[0].click());
    expect(jumps).toEqual([4]);
  });

  it('and stays readable but inert when the page offers no jump', async () => {
    const els = await pills(
      createElement(GrowthPanel, { focusedId: 'mira', reloadKey: 1 }),
    );
    expect(els.map((p) => p.textContent)).toEqual(['#8', '#42']);
    expect(els.every((p) => p.disabled)).toBe(true);
    await act(async () => els[0].click());
    expect(els[0].textContent).toBe('#8');
  });
});
