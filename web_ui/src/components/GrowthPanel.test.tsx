// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot } from 'react-dom/client';
import { expect, it } from 'vitest';
import { GrowthRingRow, type GrowthRing } from './GrowthPanel';

function exerciseLinks(kind: 'boon' | 'bogey') {
  const host = document.createElement('div');
  const root = createRoot(host);
  const jumps: number[] = [];
  const ring: GrowthRing = {
    id: kind,
    kind,
    category: kind === 'boon' ? 'skill' : 'bogey',
    content: 'A recurring trait',
    tier: 'developing',
    strength: 0.5,
    pinned: false,
    retired: false,
    receipts: [2, 4, 6, 10, 18],
  };
  const links = () => Array.from(host.querySelectorAll<HTMLButtonElement>('.growth-receipt'));
  try {
    act(() => root.render(<GrowthRingRow ring={ring} isPast={false} onJumpToMessage={(p) => jumps.push(p)} />));
    expect(links().map((b) => b.textContent)).toEqual(['#3', '#5', '#7']);
    const toggle = host.querySelector<HTMLButtonElement>('button[aria-expanded="false"]');
    expect(toggle?.textContent).toBe('+2');
    act(() => toggle!.click());
    expect(jumps).toEqual([]);
    expect(links().map((b) => b.textContent)).toEqual(['#3', '#5', '#7', '#11', '#19']);
    for (const link of links()) link.click();
    expect(toggle?.textContent).toBe('Show less');
    act(() => toggle!.click());
    return { jumps, collapsed: links().map((b) => b.textContent) };
  } finally {
    act(() => root.unmount());
  }
}

it('expands and collapses Boon message links', () => {
  const { jumps, collapsed } = exerciseLinks('boon');
  expect(jumps).toEqual([2, 4, 6, 10, 18]);
  expect(collapsed).toEqual(['#3', '#5', '#7']);
});

it('expands and collapses Bogey message links', () => {
  const { jumps, collapsed } = exerciseLinks('bogey');
  expect(jumps).toEqual([2, 4, 6, 10, 18]);
  expect(collapsed).toEqual(['#3', '#5', '#7']);
});
