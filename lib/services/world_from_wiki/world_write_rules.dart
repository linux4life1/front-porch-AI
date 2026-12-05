// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The write-side rules from the maintainer's world-craft recipe, shared by
// the write prompt and the entry reviewer: chain, don't catalogue (a
// Seireitei card mentions the invasion so Yhwach can fire next); a faction
// or place carries its roster (the Royal Guard is one card that names its
// four, not four pages); keys are doorbells a player would type.

const int kWorldShelfNamesInPrompt = 120;

const String kWorldWriteChainRule =
    'A place or faction (hub) also names one or two other cards from SHELF '
    'it should pull — the war, the king, the district — and names its '
    'notable members (up to five) or landmarks from its article, so one '
    'card leads to the next and a faction is one card, not a page per '
    'member. Keys include the titles and accentless spellings a player would '
    'type ("Your Majesty"; "Kyoraku" and "Kyōraku").';

const String kWorldEntryChainRule =
    'A place or faction fails too when it names no other card from SHELF '
    'and none of the members or landmarks its article lists.';

String worldShelfLine(List<String> names) => names.isEmpty
    ? ''
    : 'SHELF (the other cards in this world): '
          '${names.take(kWorldShelfNamesInPrompt).join(', ')}\n';
