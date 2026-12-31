// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, it } from 'vitest';
import { remapPage } from './useBookPages';

it('keeps the scene and relative position as the book reflows', () => {
  const wide = { title: 0, 'act:0': 1, 'scene:0-0': 2, 'scene:0-1': 6, end: 8 };
  const phone = { title: 0, 'act:0': 1, 'scene:0-0': 2, 'scene:0-1': 12, end: 17 };
  expect(remapPage(4, wide, phone)).toBe(7);
  expect(remapPage(16, phone, wide)).toBe(7);
  expect(remapPage(17, phone, wide)).toBe(8);
  expect(remapPage(5, {}, wide)).toBe(5);
});

it('stays at the section start when its next anchor disappears and falls back if the section is gone', () => {
  const before = { title: 0, 'scene:0-0': 2, 'scene:0-1': 6, end: 9 };
  const after = { title: 0, 'scene:0-0': 4, end: 11 };
  expect(remapPage(5, before, after)).toBe(4);
  expect(remapPage(7, before, after)).toBe(7);
  expect(remapPage(9, before, after)).toBe(11);
});
