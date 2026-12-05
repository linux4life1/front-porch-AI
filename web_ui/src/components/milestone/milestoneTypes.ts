// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


export interface MilestoneViewJson {
  id: string;
  kind: string;
  status: 'pending' | 'accepted' | 'rejected' | string;
  /** Accepted / Rejected — what a decided row says; '' while pending. */
  statusLabel: string;
  seen: boolean;
  title: string;
  pill: 'BOON' | 'BOGEY' | string;
  tierLine: string;
  text: string;
  receipt: string;
  ask: string;
  ownerName: string;
  inGroup: boolean;
  meter: number;
}

/** The card on screen, from the chat-state snapshot's `milestone`. */
export interface MilestoneShowing extends MilestoneViewJson {
  replaying: boolean;
  seed: number;
}

/** GET /api/chat/tools/growth/moments */
export interface MomentsResponse {
  revision: number;
  moments: MilestoneViewJson[];
}
