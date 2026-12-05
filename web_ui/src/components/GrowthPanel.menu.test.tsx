// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web ring row matches the desktop overflow menu: one ⋯, one pin glyph,
// and a confirm before Undo, Delete, and Reset.

import { act } from 'react-dom/test-utils';
import { createRoot, type Root } from 'react-dom/client';
import { createElement } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { GrowthPanel, GrowthRingRow, type GrowthRing } from './GrowthPanel';
import { MilestoneCard } from './milestone/MilestoneCard';
import type { MilestoneViewJson } from './milestone/milestoneTypes';

const posted: { url: string; body: Record<string, unknown> }[] = [];
const growth = {
  name: 'Mira',
  ownerId: 'mira',
  passRunning: false,
  rings: [] as GrowthRing[],
};

vi.mock('../api/client', () => ({
  api: {
    get: () => Promise.resolve(growth),
    post: (url: string, body: Record<string, unknown>) => {
      posted.push({ url, body });
      return Promise.resolve(growth);
    },
  },
}));

function ring(extra: Partial<GrowthRing> = {}): GrowthRing {
  return {
    id: 'r1',
    content: 'Keeps a spare key',
    category: 'skill',
    tier: 'developing',
    strength: 0.4,
    pinned: false,
    retired: false,
    receipts: [],
    kind: 'boon',
    bbTier: 'novice',
    ...extra,
  };
}

let container: HTMLDivElement;
let root: Root;

beforeEach(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  posted.length = 0;
  container = document.createElement('div');
  document.body.appendChild(container);
  root = createRoot(container);
});
afterEach(() => {
  act(() => root.unmount());
  container.remove();
});

async function render(el: ReturnType<typeof createElement>) {
  await act(async () => {
    root.render(el);
    await Promise.resolve();
  });
}

const button = (label: string) =>
  [...container.querySelectorAll('button')].find((b) => b.textContent === label);

const menuButton = () =>
  container.querySelector<HTMLButtonElement>('button[aria-label="Ring actions"]');

describe('the web ring row matches the desktop menu', () => {
  it('opens Pin, Edit wording, and Retire to past for a boon', async () => {
    await render(createElement(GrowthRingRow, { ring: ring(), isPast: false, act: vi.fn() }));
    expect(container.querySelectorAll('.growth-pin')).toHaveLength(0);
    expect(container.textContent).not.toContain('📌📌');
    await act(async () => menuButton()!.click());
    expect(
      [...container.querySelectorAll('[role="menuitem"]')].map((b) => b.textContent),
    ).toEqual(['Pin (never fades on its own)', 'Edit wording', 'Retire to past']);
  });

  it('an ordinary ring says Pin (never fades), and a pin is one glyph', async () => {
    await render(
      createElement(GrowthRingRow, {
        ring: ring({ kind: null, category: 'habit', pinned: false }),
        isPast: false,
        act: vi.fn(),
      }),
    );
    await act(async () => menuButton()!.click());
    expect(container.querySelector('[role="menuitem"]')?.textContent).toBe(
      'Pin (never fades)',
    );
    await render(
      createElement(GrowthRingRow, {
        ring: ring({ kind: null, category: 'habit', pinned: true }),
        isPast: false,
        act: vi.fn(),
      }),
    );
    expect(container.querySelectorAll('.growth-pin')).toHaveLength(1);
  });

  it('Undo asks, and nothing is posted until the confirm', async () => {
    const act$ = vi.fn();
    await render(
      createElement(GrowthRingRow, {
        ring: ring({ canUndo: true }),
        isPast: false,
        act: act$,
      }),
    );
    await act(async () => button('Undo')!.click());
    expect(act$).not.toHaveBeenCalled();
    expect(container.textContent).toContain('Undo the last change?');
    expect(container.textContent).toContain('There is no redo.');
    await act(async () => button('Keep it')!.click());
    expect(act$).not.toHaveBeenCalled();
    await act(async () => button('Undo')!.click());
    await act(async () => {
      [...container.querySelectorAll('button')].find(
        (b) => b.textContent === 'Undo' && b.className.includes('primary'),
      )!.click();
    });
    expect(act$).toHaveBeenCalledWith('undoBb', { ringId: 'r1' });
  });

  it('Delete forever on a past boon asks; a past bogey does not', async () => {
    const act$ = vi.fn();
    await render(
      createElement(GrowthRingRow, {
        ring: ring({ retired: true }),
        isPast: true,
        act: act$,
      }),
    );
    await act(async () => menuButton()!.click());
    await act(async () => button('Delete forever')!.click());
    expect(act$).not.toHaveBeenCalled();
    expect(container.textContent).toContain('Delete this ring forever?');
    expect(container.textContent).toContain('This cannot be undone.');
    await act(async () => button('Delete')!.click());
    expect(act$).toHaveBeenCalledWith('delete', { ringId: 'r1' });

    act$.mockClear();
    await render(
      createElement(GrowthRingRow, {
        ring: ring({ id: 'g1', kind: 'bogey', category: 'bogey', retired: true }),
        isPast: true,
        act: act$,
      }),
    );
    await act(async () => menuButton()!.click());
    await act(async () => button('Delete forever')!.click());
    expect(act$).toHaveBeenCalledWith('delete', { ringId: 'g1' });
    expect(container.textContent).not.toContain('Delete this ring forever?');
  });

  it('Reset uses the desktop sentence and posts only after Reset', async () => {
    await render(createElement(GrowthPanel, { reloadKey: 1 }));
    await act(async () => {
      await Promise.resolve();
    });
    await act(async () => button('Reset')!.click());
    expect(posted).toHaveLength(0);
    expect(container.textContent).toContain("Reset Mira's growth?");
    expect(container.textContent).toContain(
      'including past growth and the pre-rings archive',
    );
    const confirm = container.querySelector<HTMLButtonElement>('.danger-btn');
    expect(confirm?.textContent).toBe('Reset');
    await act(async () => confirm!.click());
    expect(posted.some((p) => p.body.action === 'reset')).toBe(true);
  });

  it('the milestone mark is the sparkle, not a text glyph', async () => {
    const view: MilestoneViewJson = {
      id: 'm1',
      kind: 'boon_faded',
      status: 'pending',
      statusLabel: '',
      seen: false,
      title: 'Boon faded',
      pill: 'BOON',
      tierLine: 'Novice',
      text: 'Keeps a spare key',
      receipt: '',
      ask: 'Mira has let this go. Let it expire?',
      ownerName: 'Mira',
      inGroup: false,
      meter: 0.3,
    };
    await render(
      createElement(MilestoneCard, {
        view,
        replaying: false,
        busy: false,
        badge: 1,
        onAccept: () => {},
        onReject: () => {},
        onClose: () => {},
      }),
    );
    expect(container.querySelector('.ms-star svg')).not.toBeNull();
    expect(container.textContent).not.toContain('✦');
    expect(container.textContent).toContain('Boon faded');
    expect(container.textContent).toContain('Mira has let this go. Let it expire?');
  });
});
