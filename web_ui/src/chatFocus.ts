// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Which cast member the chat sidebar and its panels show. A tapped member is a
// pin until the next turn (the page clears it); otherwise the sidebar follows
// the speaker, exactly like the desktop's `focusedChatParticipant`.

export interface FocusCastMember {
  id: string;
  isHost: boolean;
}

/**
 * The member to show: the pinned one, else the member speaking now (or whose
 * reply landed last, from the host's `activeSpeakerId`), else the host, else
 * the first member. Null only for an empty cast or an older host that sends
 * neither field (callers then fall back as before).
 */
export function resolveFocusedId(
  cast: readonly FocusCastMember[],
  pinnedId: string | null | undefined,
  activeSpeakerId: string | null | undefined,
): string | null {
  if (pinnedId && cast.some((c) => c.id === pinnedId)) return pinnedId;
  if (activeSpeakerId && cast.some((c) => c.id === activeSpeakerId)) return activeSpeakerId;
  return cast.find((c) => c.isHost)?.id ?? cast[0]?.id ?? null;
}
