// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The character an open tools editor belongs to. The sidebar follows the
// speaker, so the member on screen can change while a journal, growth or Data
// Bank editor is open. That editor keeps its own owner: the title still names
// them, and Save writes to them, not to whoever is talking by then.

export interface EditorOwner {
  /** Cast id the editor was opened for (empty in a 1:1, where the chat itself
   *  is the owner). */
  id: string;
  name: string;
  /** The `?participant=` query the editor's calls use, captured at open. */
  q: string;
}

/** Pin the member a tools editor is opened for. `id` is the tools snapshot's
 *  `focusedId`, or the journal/growth response's `ownerId`, so it matches the
 *  data that was on screen when the editor opened. */
export function editorOwner(id: string | null | undefined, name: string): EditorOwner {
  const ownerId = id ?? '';
  return {
    id: ownerId,
    name,
    q: ownerId ? `?participant=${encodeURIComponent(ownerId)}` : '',
  };
}
