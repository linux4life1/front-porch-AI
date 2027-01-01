// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// GET /api/chat/state payload. Lives here so the session hook and the page
// share one type without importing ChatPage.

import { type CastMember } from '../../components/CastBar';
import { type ToolSupport } from '../../components/ToolCallingPill';
import { type MilestoneShowing } from '../../components/milestone/milestoneTypes';
import { type PromptSourceState } from '../../components/PromptSource';
import { type DirectorState, type ExitUndo } from '../../components/DirectorStrip';
import {
  type ChatThemeOverrides,
  type LoreEntry,
  type Message,
  type Realism,
} from '../../components/chatTypes';
import { type PendingSkip } from '../../components/SkipConfirmSheet';
import type { SlopException } from '../../components/SlopReview';

export interface ChatState {
  chatSlopCheck?: boolean;
  chatSlopExceptions?: SlopException[];
  character: { name: string; id: string } | null;
  chatTitle?: string | null;
  sessionId: string | null;
  messages: Message[];
  isGenerating: boolean;
  isSettlingTurn?: boolean;
  isSendWaitingOnSettle?: boolean;
  isLoadingSession?: boolean;
  isBackfillingHistory?: boolean;
  hasOlderHistory?: boolean;
  isEvaluatingRealism?: boolean;
  isCheckingCompletion?: boolean;
  isProcessingGreeting?: boolean;
  isVerifyingRealism?: boolean;
  realismEvalText?: string;
  isGroupMode?: boolean;
  groupId?: string | null;
  /** The member speaking now, or whose reply landed last; the sidebar follows
   *  it unless the user tapped a member. Absent from an older desktop. */
  activeSpeakerId?: string | null;
  realism?: Realism;
  /** Appearance → Mood on the character, its Drama and the desktop's colours
   *  for it (theme/moodAtmosphere.ts). Absent from an older desktop. */
  moodOnCharacter?: string;
  moodDrama?: number;
  moodPaints?: unknown;
  lorebook?: LoreEntry[];
  /** The group's stored lorebook could not be read (its entries are unused). */
  groupLorebookUnreadable?: boolean;
  loreTokens?: number;
  loreBudget?: number;
  loreOverflow?: string[];
  authorNote?: string;
  authorNoteDepth?: number;
  /** The chat's Author's Note switch; absent from an older desktop (on). */
  authorNoteEnabled?: boolean;
  greetingIndex?: number;
  totalGreetings?: number;
  expressionLabel?: string;
  absencePhrase?: string | null;
  summary?: string;
  cast?: CastMember[];
  guestActivity?: { status: string | null; isError: boolean; busy: boolean; atComposer?: boolean };
  /** Index of the host reply buried under trailing Scene Guest chimes — the
   *  bubble that gets the desktop's "Regenerate main character" (the host
   *  index, never 0-as-truthy). Absent/null when it does not apply. */
  regenerableHostBelowGuests?: number | null;
  director?: DirectorState;
  exitUndo?: ExitUndo | null;
  stoppedReply?: { notice: string; canRetry: boolean } | null;
  pendingDetection?: string | null;
  pendingPicker?: { filter: string; full: boolean } | null;
  pendingPlaceMove?: { id: string; name: string } | null;
  pendingMint?: { name: string; descriptor: string; settingName?: string } | null;
  chanceTime?: { pending: boolean; event?: string; kind?: string; label?: string; emoji?: string };
  milestone?: MilestoneShowing;
  imagePromptReview?: string;
  pendingSkip?: PendingSkip | null;
  toolSupport?: ToolSupport;
  themeOverrides?: ChatThemeOverrides;
  scene?: unknown;
  sceneBackdrop?: { placeId: string; placeName: string; url: string } | null;
  promptSource?: PromptSourceState;
  llmReady?: boolean;
  llmHint?: string | null;
  lookupSources?: { web?: boolean; wiki?: boolean };
}
