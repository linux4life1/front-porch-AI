// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How deep the wizard digs. One pick on the Book step sets every budget
// the loops read: how many cards the scout asks for, how many rounds the
// fill loop runs, how full a place must be, how many of the wiki's
// top-linked characters must be on the shelf, and how many tries each
// review loop gets. Plain Dart.

enum WorldWikiDepth { quick, full, deep }

const WorldWikiDepth kWorldWikiDepthDefault = WorldWikiDepth.full;

const int kWorldScoutCardsPerPart = 40;

const int kWorldScoutPartCardsMin = 10;

extension WorldWikiDepthX on WorldWikiDepth {
  static WorldWikiDepth fromIndex(int? i) => switch (i) {
    0 => WorldWikiDepth.quick,
    2 => WorldWikiDepth.deep,
    _ => WorldWikiDepth.full,
  };

  String get label => switch (this) {
    WorldWikiDepth.quick => 'Quick',
    WorldWikiDepth.full => 'Full',
    WorldWikiDepth.deep => 'Deep',
  };

  String get blurb => switch (this) {
    WorldWikiDepth.quick => 'About 40 cards, no review passes. Fast; the shelf may be thin.',
    WorldWikiDepth.full =>
      'About 60 cards. Factions and places name their people in their own '
          'card; the main cast gets cards. Reviewers check the shelf and '
          'every entry.',
    WorldWikiDepth.deep => 'About 200 cards. Every place gets its people; slow on a local model.',
  };

  String get cardsLabel => '~$cardTarget cards';

  String get timeHint => switch (this) {
    WorldWikiDepth.quick => 'About 10 min on a remote model',
    WorldWikiDepth.full => 'About 40 min on a remote model',
    WorldWikiDepth.deep => 'Hours; run it overnight',
  };

  int get cardTarget => switch (this) {
    WorldWikiDepth.quick => 40,
    WorldWikiDepth.full => 60,
    WorldWikiDepth.deep => 200,
  };

  bool get memberCards => this == WorldWikiDepth.deep;

  (int, int) get scoutRange => switch (this) {
    WorldWikiDepth.quick => (30, 40),
    WorldWikiDepth.full => (30, 45),
    WorldWikiDepth.deep => (50, 80),
  };

  int get scoutParts => (scoutRange.$2 / kWorldScoutCardsPerPart).ceil();

  int get perPlaceMin => switch (this) {
    WorldWikiDepth.quick => 2,
    WorldWikiDepth.full => 4,
    WorldWikiDepth.deep => 6,
  };

  int get topPeople => switch (this) {
    WorldWikiDepth.quick => 6,
    WorldWikiDepth.full => 20,
    WorldWikiDepth.deep => 40,
  };

  int get fillRounds => switch (this) {
    WorldWikiDepth.quick => 0,
    WorldWikiDepth.full => 2,
    WorldWikiDepth.deep => 3,
  };

  int get tries => switch (this) {
    WorldWikiDepth.quick => 1,
    WorldWikiDepth.full => 2,
    WorldWikiDepth.deep => 3,
  };

  bool get reviews => this != WorldWikiDepth.quick;
}
