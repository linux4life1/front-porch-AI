// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

export type SearchChunk<T> = { hits: T[]; nextCursor: number | null; scanned: number };
export const archivePageSize = 40;

/** Continue through bounded server chunks until a user-facing page fills or
 * the archive is exhausted. Keep the exact remaining limit, never drop
 * additional hits at a chunk boundary, and yield before another request. */
export async function scanArchivePage<T>(
  fetchChunk: (before: number | null, limit: number) => Promise<SearchChunk<T>>,
  isActive: () => boolean,
  onChunk: (chunk: SearchChunk<T>) => void,
  before: number | null,
) {
  let remaining = archivePageSize;
  let cursor = before;
  while (isActive()) {
    const chunk = await fetchChunk(cursor, remaining);
    if (!isActive()) return;
    onChunk(chunk);
    remaining -= chunk.hits.length;
    cursor = chunk.nextCursor;
    if (remaining <= 0 || cursor == null) return;
    await new Promise<void>((resolve) => setTimeout(resolve, 16));
  }
}

/** Preserve the exact excerpt text while marking literal, case-insensitive
 * terms. React renders these as text children, never HTML. */
export function archiveSnippetParts(snippet: string, query: string) {
  const normalized = query.trim().replace(/\s+/g, ' ');
  if (!normalized) return [{ text: snippet, matched: false }];
  const needle = new RegExp(normalized.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'giu');
  const parts: { text: string; matched: boolean }[] = [];
  let start = 0;
  for (const match of snippet.matchAll(needle)) {
    const index = match.index!;
    if (index > start) parts.push({ text: snippet.slice(start, index), matched: false });
    parts.push({ text: match[0], matched: true });
    start = index + match[0].length;
  }
  if (start < snippet.length) parts.push({ text: snippet.slice(start), matched: false });
  return parts;
}
