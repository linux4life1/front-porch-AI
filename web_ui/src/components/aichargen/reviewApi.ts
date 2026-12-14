// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Review step's data (PR 8d): the saved card's text fields, tags, seeds
// and full lorebook entries from /detail, and the one save verb the step
// needs. The review rewrites and the example dialogue stay in profileApi.ts
// (they were already the Greetings step's).

import { api } from '../../api/client';
import type { ZonosAccent } from '../ZonosAccentFields';
import type { LoreEntry } from '../LoreEntriesEditor';
import { traitKitFromDetail, type GreetingSeed, type TraitKitEntry } from '../realism/realismTypes';
import { alignSeeds } from './greetingsApi';

export type ReviewDetail = {
  name: string;
  ttsVoice: string;
  zonosAccent: ZonosAccent | null;
  description: string;
  personality: string;
  scenario: string;
  firstMessage: string;
  systemPrompt: string;
  alternateGreetings: string[];
  seeds: (GreetingSeed | null)[];
  tags: string[];
  lorebook: LoreEntry[];
  traitKit: TraitKitEntry[];
  /** Explicit false opts new chats out. Null and true do not. */
  boonsBogiesChoice: boolean | null;
};

const str = (v: unknown) => (typeof v === 'string' ? v : '');
const enc = encodeURIComponent;

/** A saved card as the Review step shows it. The lorebook keeps every field
 *  the card carries (the entry editor round-trips the ones it does not edit). */
export async function loadReviewDetail(id: string): Promise<ReviewDetail> {
  const d = await api.get<Record<string, any>>(`/api/characters/${enc(id)}/detail`);
  const alts = Array.isArray(d.alternateGreetings) ? d.alternateGreetings.map(str) : [];
  const rawSeeds = d.realism?.greetingSeeds;
  const seeds = Array.isArray(rawSeeds) ? (rawSeeds as (GreetingSeed | null)[]) : [];
  const rawLore = Array.isArray(d.lorebook?.entries) ? d.lorebook.entries : [];
  const lorebook = rawLore
    .filter((e: unknown): e is Record<string, unknown> => !!e && typeof e === 'object')
    .map(
      (e: Record<string, unknown>) =>
        ({
          name: '',
          key: '',
          content: '',
          enabled: true,
          constant: false,
          stickyDepth: 1,
          ...e,
        }) as LoreEntry,
    );
  return {
    name: str(d.name),
    ttsVoice: str(d.ttsVoice),
    zonosAccent: d.zonosAccent ?? null,
    description: str(d.description),
    personality: str(d.personality),
    scenario: str(d.scenario),
    firstMessage: str(d.firstMessage),
    systemPrompt: str(d.systemPrompt),
    alternateGreetings: alts,
    seeds: alignSeeds(seeds, alts.length) as (GreetingSeed | null)[],
    tags: Array.isArray(d.tags) ? d.tags.map(str) : [],
    lorebook,
    traitKit: traitKitFromDetail(d.realism?.traitKit),
    boonsBogiesChoice:
      d.realism?.boonsBogiesEnabled === true
        ? true
        : d.realism?.boonsBogiesEnabled === false
          ? false
          : null,
  };
}

/** One partial update: only the keys sent are touched by the host. */
export const saveFields = (id: string, fields: Record<string, unknown>) =>
  api.post(`/api/characters/${enc(id)}`, fields);
