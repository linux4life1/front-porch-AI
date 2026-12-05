// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';

class GenTurn {
  GenTurn({
    required this.mode,
    required this.guestSpeaker,
    required this.epoch,
    required this.autonomous,
    required this.directUserSend,
    this.forcedWebQuery,
    this.forcedWikiQuery,
  });

  final GenerationMode mode;
  final CharacterCard? guestSpeaker;
  final int epoch;
  final bool autonomous;

  final bool directUserSend;

  final String? forcedWebQuery;

  final String? forcedWikiQuery;

  String regenCritique = '';

  late CharacterCard speakingCharacter;
  BotCardSnapshot? botCard;
  bool get speaksAsBot => botCard != null;

  TurnRotation? rotationBeforePick;
  bool replyLanded = false;
  late String userName;
  String? originalModelName;

  late String systemPrompt;
  String loreBefore = '';
  String loreAfter = '';
  String loreAnTop = '';
  String loreAnBottom = '';
  String loreExTop = '';
  String loreExBottom = '';
  List<LoreDepthEntry> loreDepth = const [];
  late String personaBlock;
  late String userPersonaBlock;
  late String scenario;
  late String suffix;
  String mesExampleBlock = '';
  String speakerCardBlock = '';
  String toolRulesBlock = ''; // after-lookup lines; seat in plan_register

  String growthBlock = '';
  String postHistoryBlock = '';
  String authorNoteBlock = '';
  String summaryBlock = '';
  String journalBlock = '';
  Set<int> expandedJournalPositions = const {};

  String ragQuery = '';

  String ragHotJournalLine = '';

  List<String> journalCoverLines = const [];

  String history = '';

  String latestTurn = '';
  int droppedMessages = 0;
  int historyBudget = 0;
  late PromptPlan plan;

  String memoriesBlock = '';

  Map<String, dynamic>? ragReceipt;

  Map<String, dynamic>? searchReceipt;

  Map<String, dynamic>? wikiReceipt;

  void recordLookupReceipts({
    Map<String, dynamic>? search,
    Map<String, dynamic>? wiki,
  }) {
    if (search != null &&
        (search['source'] != 'wiki' || searchReceipt == null)) {
      searchReceipt = search;
    }
    wikiReceipt = wiki ?? wikiReceipt;
  }

  Map<String, dynamic>? toolReceipt;

  List<UserToolCard> userToolCards = const [];

  late List<String> stopList;
  late Stream<String> stream;
  late ChatGenerationSettings g2; // alias of _sessionGenSettings
  bool isLocalBackend = false;
  Timer? perfPoller; // cancelled at first-token, cancel-path, and postgen (H7)

  String accumulatedResponse = '';
  late ChatMessage streamTarget;

  DateTime? thinkStartedAt;

  void sealThinkClock() {
    streamTarget.thinkingStartTime = null;
    final started = thinkStartedAt;
    if (started == null || streamTarget.thinkingDurationMs > 0) return;
    final ms = DateTime.now().difference(started).inMilliseconds;
    streamTarget.thinkingDurationMs = ms <= 0 ? 1 : ms;
  }

  String continuePrefix = '';
}
