// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { describe, expect, it, vi } from 'vitest';
import { archiveSnippetParts, scanArchivePage, type SearchChunk } from './archiveSearchPaging';

describe('archive search automatic bounded paging', () => {
  it('continues across empty chunks until a rare hit or true exhaustion', async () => {
    const seen: SearchChunk<string>[] = [];
    const get = vi.fn()
      .mockResolvedValueOnce({ hits: [], nextCursor: 9000, scanned: 4096 })
      .mockResolvedValueOnce({ hits: [], nextCursor: 4000, scanned: 4096 })
      .mockResolvedValueOnce({ hits: ['rare'], nextCursor: null, scanned: 1300 });
    await scanArchivePage<string>(get, () => true, (chunk) => seen.push(chunk), null);
    expect(get.mock.calls).toEqual([[null, 40], [9000, 40], [4000, 40]]);
    expect(seen.flatMap((chunk) => chunk.hits)).toEqual(['rare']);
    expect(seen[seen.length - 1]?.nextCursor).toBeNull();
    const empty = vi.fn()
      .mockResolvedValueOnce({ hits: [], nextCursor: 17, scanned: 4096 })
      .mockResolvedValueOnce({ hits: [], nextCursor: null, scanned: 17 });
    const chunks: SearchChunk<string>[] = [];
    await scanArchivePage<string>(empty, () => true, (chunk) => chunks.push(chunk), null);
    expect(chunks).toHaveLength(2);
    expect(chunks[chunks.length - 1]?.nextCursor).toBeNull();
    expect(chunks.flatMap((chunk) => chunk.hits)).toEqual([]);
  });

  it('asks for the exact remaining limit and resumes without duplicates or skipped hits', async () => {
    const newest = ['40', '39', '38'];
    const rest = Array.from({ length: 37 }, (_, i) => String(37 - i));
    const get = vi.fn()
      .mockResolvedValueOnce({ hits: newest, nextCursor: 101, scanned: 4096 })
      .mockResolvedValueOnce({ hits: rest, nextCursor: 1, scanned: 37 });
    const chunks: SearchChunk<string>[] = [];
    await scanArchivePage<string>(get, () => true, (chunk) => chunks.push(chunk), null);
    expect(get.mock.calls).toEqual([[null, 40], [101, 37]]);
    const first = chunks.flatMap((chunk) => chunk.hits);
    expect(first).toHaveLength(40);
    const last = vi.fn().mockResolvedValue({ hits: ['0'], nextCursor: null, scanned: 1 });
    await scanArchivePage<string>(last, () => true, (chunk) => chunks.push(chunk), chunks[1].nextCursor);
    expect(last.mock.calls).toEqual([[1, 40]]);
    expect(new Set(chunks.flatMap((chunk) => chunk.hits)).size).toBe(41);
  });

  it('drops cancelled/superseded in-flight responses and does not launch another chunk', async () => {
    let epoch = 1;
    const seen: SearchChunk<string>[] = [];
    let deliver!: (chunk: SearchChunk<string>) => void;
    const pending = new Promise<SearchChunk<string>>((resolve) => { deliver = resolve; });
    const stale = vi.fn().mockReturnValue(pending);
    const old = scanArchivePage<string>(stale, () => epoch === 1, (chunk) => seen.push(chunk), null);
    epoch = 2;
    const fresh = vi.fn().mockResolvedValue({ hits: ['new query'], nextCursor: null, scanned: 1 });
    await scanArchivePage<string>(fresh, () => epoch === 2, (chunk) => seen.push(chunk), null);
    deliver({ hits: ['stale query'], nextCursor: 10, scanned: 4096 });
    await old;
    expect(stale).toHaveBeenCalledTimes(1);
    expect(fresh).toHaveBeenCalledTimes(1);
    expect(seen.flatMap((chunk) => chunk.hits)).toEqual(['new query']);
  });
});


describe('archive snippet highlight', () => {
  it('matches escaped literals case-insensitively and preserves the original accessible text', () => {
    const text = 'A+b? <tag> A+B? and a b.';
    const parts = archiveSnippetParts(text, 'a+b?');
    expect(parts.filter((p) => p.matched).map((p) => p.text)).toEqual(['A+b?', 'A+B?']);
    expect(parts.map((p) => p.text).join('')).toBe(text);
    expect(archiveSnippetParts('plain', '[.*]')).toEqual([{ text: 'plain', matched: false }]);
  });
  it('matches display-normalized whitespace without producing markup', () => {
    const parts = archiveSnippetParts('the silver key lies here', 'SILVER  KEY');
    expect(parts.filter((p) => p.matched).map((p) => p.text)).toEqual(['silver key']);
    expect(parts.map((p) => p.text).join('')).toBe('the silver key lies here');
  });
});
