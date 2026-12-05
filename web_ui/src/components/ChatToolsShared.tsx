// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared chat-tools snapshot type and the two tiny field widgets every
// section uses. Lives beside the shell so Memory / Realism / Objectives
// do not circular-import ChatTools.tsx.

import { useEffect, useState } from 'react';
import { type ObjectiveView } from './ObjectivesPanel';

export interface GroupBlock {
  name: string;
  turnOrder: string;
  directorMode: boolean;
  systemPrompt: string;
  scenario: string;
  firstMessage: string;
  alternateGreetings?: string[];
  greetingSeeds?: unknown[];
  members: { id: string; name: string; prompt: string; dbId?: string }[];
}

export interface ToolsState {
  wikiBaseUrl?: string;
  wikiSavedUrls?: string[];
  /** Realism runs: Porch Life allows it AND this chat's own switch. */
  realismEnabled: boolean;
  /** Porch Life allows Realism (additive: absent on an older desktop). */
  realismAllowed?: boolean;
  /** This chat's own Realism switch, kept while Porch Life blocks it
   *  (additive: an older desktop sends only realismEnabled). */
  realismSwitch?: boolean;
  /** Set only in a group, for a full member: the Realism, Needs and
   *  Afterglow switches then route at memberRealism / memberNeeds /
   *  memberAfterglow with this id (additive: absent = 1:1 or a guest). */
  memberId?: string | null;
  needsEnabled: boolean;
  /** Porch Life allows Needs (additive: absent on an older desktop). */
  needsAllowed?: boolean;
  /** Ruling 18's Boons & Bogies switch for this chat / focused member
   *  (additive: absent on an older desktop, where the line does not show). */
  boonsBogiesEnabled?: boolean;
  /** Porch Life allows Boons & Bogies (Growth AND the feature switch). */
  boonsBogiesAllowed?: boolean;
  /** The rings the switch governs, boons then bogies (additive) — the same
   *  wire shape the Growth panel's endpoint emits. */
  boonsBogiesRings?: import('./GrowthPanel').GrowthRing[];
  /** The bogey cap the desktop's BOGIES header prints ("2 of 3"). */
  boonsBogiesBogeyCap?: number;
  realismOneShotEval: boolean;
  realismOneShotMode?: 'auto' | 'on' | 'off';
  memory: {
    ragEnabled: boolean;
    /** 'group' when the switch and the count are the group's own (additive:
     *  absent on an older desktop, where they were global). */
    ragScope?: 'group' | 'global';
    /** The global Memory setting (additive). In a group the switch only takes
     *  effect while this is on, so it is greyed while this is false. */
    ragGlobalEnabled?: boolean;
    ragRetrievalCount: number;
    ragWindowSize: number;
    journalEnabled: boolean;
    journalInterval: number;
    journalReviewFirst?: boolean;
    importLlmertaPorchMemories?: boolean;
    growthEnabled: boolean;
    growthInterval: number;
    growthReviewFirst: boolean;
    embedding?: {
      available?: boolean;
      modelOnDisk?: boolean;
      settingUp?: boolean;
      setupProgress?: number;
      setupStatus?: string;
      setupError?: string | null;
      lastEngineError?: string | null;
    } | null;
    lastRagReceipt?: {
      status?: 'ok' | 'error' | 'not_operational' | 'skipped_no_cues';
      found: number;
      journal_deduped: number;
      budget_trimmed: number;
      injected: Array<{
        pos: number;
        day?: number | null;
        other_chat: boolean;
        preview: string;
      }>;
    } | null;
  };
  summary: {
    text: string;
    paused: boolean;
    isGenerating: boolean;
    lastIndex: number;
  };
  chaos: {
    enabled: boolean;
    nsfwEnabled: boolean;
    pressure: number;
    hasPendingEvent: boolean;
    adultAllowed?: boolean;
    base?: number;
    growth?: number;
    cooldownTurns?: number;
    /** PR 5b: set in a group — this block speaks for that member, and
     *  the chaos toggles route at memberChaos / memberChaosNsfw with the
     *  id, and the spin carries it (additive: absent = 1:1 or a guest). */
    memberId?: string | null;
    /** Every full cast member's on/off, for the dice on the cast chips. */
    cast?: { memberId: string; name: string; enabled: boolean }[];
  };
  nsfw: {
    cooldownEnabled: boolean;
    afterglowAllowed?: boolean;
    afterglowSwitch?: boolean;
    /** In a group, each member's own switch; absent in a 1:1. */
    members?: { id: string; name: string; afterglow: boolean }[];
    refractoryMinutesRemaining: number;
    refractoryClockRunning: boolean;
    refractoryLabel: string;
    arousalLevel: number;
    arousalTier: string;
    /** Heat, closeness to release (docs/design/heat-meter.md): shown under
     *  Lust whenever Lust is. Absent on an older desktop, which hides it. */
    heatLevel?: number;
    heatTier?: string;
  };
  ambitions?: Array<{ text: string; progress: number; stage: string; step?: string | null }>;
  pocketsSwitch?: boolean | null;
  pocketsAllowed?: boolean;
  pocketsName?: string | null;
  pocketsMemberId?: string | null;
  pockets?: {
    worn?: Array<{ name: string; state?: string }>;
    carrying?: Array<{ name: string; state?: string }>;
    set_aside?: Array<{ name: string; state?: string; clothing?: boolean; day?: number }>;
  } | null;
  time: {
    timeOfDay: string;
    dayCount: number;
    weekday: string;
    passageEnabled: boolean;
    clockRunning?: boolean;
    weather?: {
      condition: string;
      temp: string;
      season: string;
      label: string;
      emoji: string;
      segment?: string | null;
      segmentCondition?: string | null;
      tempC?: number | null;
      tempF?: number | null;
      unit?: string | null;
      dayLabel?: string | null;
      tomorrow?: {
        condition: string;
        temp: string;
        season: string;
        label: string;
        emoji: string;
      } | null;
    } | null;
    clock?: string;
    date?: string;
    dateLong?: string;
    storyClock?: string;
    storyStartDate?: string;
    presence?: string | null;
    todaySentence?: string | null;
  };
  objectives: {
    primary: ObjectiveView | null;
    secondary: ObjectiveView[];
    isChecking: boolean;
    enabled?: boolean;
    tally?: string;
  };
  focusedId?: string | null;
  group?: GroupBlock | null;
  /** Group Dynamics (read-only): the focused member's feelings toward each
   *  other member. Null/absent outside a group, with Realism off, or for a
   *  scene guest (additive: absent on an older desktop). */
  groupDynamics?: {
    member: string;
    /** False when the group is outside 2 to 4 full members. */
    tracked: boolean;
    feelings: Array<{ id: string; name: string; score: number; tier: string; percent: number }>;
  } | null;
}

export type ToolsApply = (p: Promise<unknown>) => void;
export type ToolsSettings = (fields: Record<string, unknown>) => void;
export type ToolsToggle = (name: string, value: boolean, extra?: Record<string, unknown>) => void;

/** Small labelled on/off switch. */
export function Toggle({
  label,
  value,
  onChange,
  disabled,
}: {
  label: string;
  value: boolean;
  onChange: (v: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <label className={`tool-toggle${disabled ? ' is-locked' : ''}`}>
      <span>{label}</span>
      <input type="checkbox" checked={value} disabled={disabled} onChange={(e) => onChange(e.target.checked)} />
    </label>
  );
}

/** Number field that commits on blur / Enter (avoids a save per keystroke). */
export function NumField({
  label,
  value,
  onCommit,
}: {
  label: string;
  value: number;
  onCommit: (v: number) => void;
}) {
  const [draft, setDraft] = useState(String(value));
  useEffect(() => setDraft(String(value)), [value]);
  const commit = () => {
    const n = parseInt(draft, 10);
    if (!Number.isNaN(n) && n !== value) onCommit(n);
  };
  return (
    <label className="tool-num">
      <span>{label}</span>
      <input
        type="number"
        value={draft}
        onChange={(e) => setDraft(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => e.key === 'Enter' && commit()}
      />
    </label>
  );
}
