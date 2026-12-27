// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { afterEach, expect, test, vi } from 'vitest';
import { copyText } from './copyText';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

test('copyText writes through navigator.clipboard in a secure context', async () => {
  const writeText = vi.fn().mockResolvedValue(undefined);
  vi.stubGlobal('navigator', { clipboard: { writeText } });
  await expect(copyText('raw *stars* and "quotes"')).resolves.toBe(true);
  expect(writeText).toHaveBeenCalledWith('raw *stars* and "quotes"');
});

test('copyText falls back to a hidden textarea when clipboard is missing', async () => {
  vi.stubGlobal('navigator', {});
  const exec = vi.fn().mockReturnValue(true);
  Object.defineProperty(document, 'execCommand', { configurable: true, value: exec });
  await expect(copyText('lan http copy')).resolves.toBe(true);
  expect(exec).toHaveBeenCalledWith('copy');
  expect(document.querySelector('textarea')).toBeNull();
});
