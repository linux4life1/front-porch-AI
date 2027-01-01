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
import 'package:front_porch_ai/services/chat/doors/turn/scenario_prompt.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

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
  SpeakerHistory? speakerHistory;
  String awayExperienceBlock = '';
  BotCardSnapshot? botCard;
  bool get speaksAsBot => botCard != null;
  ScenarioCardSnapshot? scenarioCard;
  bool get facilitatesScenario => scenarioCard != null;
  bool get continuesScenario =>
      facilitatesScenario && mode == GenerationMode.continue_;

  /// Continue can reuse an imported assistant message with no presentation.
  void stampScenarioContinuation() {
    if (!facilitatesScenario || mode != GenerationMode.continue_) return;
    streamTarget.activeMetadata = {
      ...?streamTarget.activeMetadata,
      'presentation': scenarioPresentation,
    };
  }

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

  /// History-safe narrator prose sent separately from the Continue request.
  String? scenarioContinueSeed;
  List<ChatMessage>? scenarioContinueHistory;
  ({ChatMessage reply, String text, String visible, int revision})?
  scenarioContinueTarget;

  bool matchesScenarioDraftTarget(ChatMessage? current) {
    if (!continuesScenario) {
      return identical(current, streamTarget) && streamTarget.editRevision == 0;
    }
    final target = scenarioContinueTarget;
    return target != null &&
        identical(current, target.reply) &&
        target.reply.text == target.text &&
        target.reply.editRevision == target.revision;
  }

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

  int _remainingHistoryTokens = 0;

  bool innerLifeCueSent = false;

  // The hint is at most one short line. Leave room for token estimation
  // and framing. Never move the history window to make the hint fit.
  bool get hasRoomForInnerCue => _remainingHistoryTokens > 160;

  void useHistory(
    ({String history, String latestTurn, int droppedCount, int tokenCount})
    result, {
    int memoryTokens = 0,
  }) {
    history = result.history;
    latestTurn = result.latestTurn;
    droppedMessages = result.droppedCount;
    _remainingHistoryTokens = historyBudget - result.tokenCount - memoryTokens;
  }

  late PromptPlan plan;

  String memoriesBlock = '';

  String? bogeyReceipt;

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
  bool scenarioCallReply = false;
  List<OutputSanitizerRule>? scenarioSanitizerRules;

  String assembleReply(String prefix, String newPart) =>
      mode == GenerationMode.continue_
      ? glueContinueText(
          prefix,
          newPart,
          attachLeadingPunctuation: continuesScenario,
        )
      : (continuePrefix + newPart).trim();

  String prepareScenarioReply() {
    final draft = continuesScenario
        ? scenarioContinuationFragment(
            scenarioContinueTarget?.visible ?? '',
            accumulatedResponse,
          )
        : scenarioCallReply
        ? scenarioContinuationProse(accumulatedResponse)
        : accumulatedResponse;
    final rules = scenarioSanitizerRules;
    return rules == null
        ? closeOpenThink(draft)
        : sanitizeScenarioReply(draft, rules);
  }

  late ChatGenerationSettings g2; // alias of _sessionGenSettings
  bool isLocalBackend = false;
  Timer? perfPoller; // cancelled at first-token, cancel-path, and postgen (H7)

  String accumulatedResponse = '';
  late ChatMessage streamTarget;

  void discardEmptyScenarioDraft(List<ChatMessage> messages) {
    if (facilitatesScenario &&
        !continuesScenario &&
        replyLanded &&
        streamTarget.text.isEmpty &&
        streamTarget.editRevision == 0 &&
        messages.remove(streamTarget)) {
      replyLanded = false;
    }
  }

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
