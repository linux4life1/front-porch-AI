// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { describe, expect, it } from 'vitest';
import {
  chatExportFilename,
  chatExportSuccessMessage,
  type ChatExportLane,
} from './chatPackage';

describe('chat export lanes', () => {
  it('keeps fpchat and jsonl filenames and adds txt and html', () => {
    const lanes: ChatExportLane[] = ['fpchat', 'jsonl', 'txt', 'html'];
    for (const lane of lanes) {
      const name = chatExportFilename('Misty Card', lane);
      expect(name.startsWith('Misty_Card_')).toBe(true);
      expect(name.endsWith(`.${lane}`)).toBe(true);
    }
  });

  it('names each export success without changing the old transcript copy', () => {
    expect(chatExportSuccessMessage('fpchat')).toBe('Full Front Porch chat exported');
    expect(chatExportSuccessMessage('jsonl')).toBe('Transcript exported');
    expect(chatExportSuccessMessage('txt')).toBe('Plain text chat exported');
    expect(chatExportSuccessMessage('html')).toBe('HTML chat exported');
  });
});
