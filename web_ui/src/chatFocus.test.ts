// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { describe, expect, it } from 'vitest';
import { resolveFocusedId } from './chatFocus';

const cast = [
  { id: 'host', isHost: true },
  { id: 'ayla', isHost: false },
  { id: 'tamsin', isHost: false },
];

describe('resolveFocusedId', () => {
  it('follows the speaker, but a tapped member wins until released', () => {
    expect(resolveFocusedId(cast, null, 'tamsin')).toBe('tamsin');
    expect(resolveFocusedId(cast, 'ayla', 'tamsin')).toBe('ayla');
    expect(resolveFocusedId(cast, 'gone', 'left')).toBe('host');
  });

  it('falls back to the host, then the first member, before a chat speaks', () => {
    expect(resolveFocusedId(cast, null, null)).toBe('host');
    expect(resolveFocusedId([{ id: 'only', isHost: false }], null, null)).toBe('only');
    expect(resolveFocusedId([], 'ayla', 'tamsin')).toBeNull();
  });
});
