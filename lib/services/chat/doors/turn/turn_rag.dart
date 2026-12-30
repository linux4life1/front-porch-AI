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

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/rag_injection/question_recall.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'pov_recall.dart';

const int kRagMemoryBudgetCapTokens = 1200;

class TurnRag {
  TurnRag(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  MemoryService? get _memoryService => _d.services.memory();
  SessionStore get _sessions => _d.doors.sessions();
  RealismGraph get _g => _d.doors.graph();
  PromptHistory get _transcript => _a.history;
  SessionHistoryWindow get _history => _sessions.history;
  GroupMemberSettings get _members => _d.doors.entry().members;
  GroupChat? get _activeGroup => _session.activeGroup;
  bool get _isNewChat => _sessions.isNewChat;
  bool get _clockRunning => _d.doors.controls().clockRunning;
  String get _characterEmotion => _g.registers.emotion;
  RelationshipService get _relationshipService => _g.relationship;
  TimeService get _timeService => _g.time;
  Future<void> _awaitHistoryHydrated() =>
      _sessions.window.awaitHistoryHydrated();

  Future<void> retrieve(GenTurn t) async {
    final effectiveRagEnabled =
        _storageService.memorySettings.ragEnabled &&
        (_activeGroup == null || _members.groupRagEnabled);

    if (t.facilitatesScenario) return;

    if (_isNewChat) {
      debugPrint('[RAG:Chat] Skipping memory retrieval - new chat in progress');
    } else if (t.mode == GenerationMode.continue_) {
      debugPrint('[RAG:Chat] Skipping memory retrieval — Continue');
    } else if (t.guestSpeaker != null) {
      debugPrint('[RAG:Chat] Skipping memory retrieval — Scene Guest turn');
    } else if ((t.droppedMessages > 0 || _history.basePosition > 0) &&
        _memoryService != null &&
        effectiveRagEnabled) {
      debugPrint(
        '[RAG:Chat] ── Prompt assembly: ${t.droppedMessages} in-window '
        'dropped, base=${_history.basePosition}, triggering retrieval ──',
      );
      try {
        await _awaitHistoryHydrated();
        // A returning member queries from their own view of the scene.
        final querySource =
            t.speakerHistory?.visibleMessages ??
            (_activeGroup == null ? _session.messages : _session.messages.where((m) => !m.isPrivateCutaway).toList());
        t.ragQuery = composeRagQuery(
          emotion: _characterEmotion,
          fixation: _relationshipService.activeFixation,
          hotJournalLine: t.ragHotJournalLine,
          lastWords: lastWordsFromMessages(querySource),
        );
        final queryMessages = t.ragQuery;
        final reaching = isReachingForQuote(
          lastSpokenLineFromMessages(querySource),
        );
        final direct =
            !reaching &&
            t.mode == GenerationMode.normal &&
            querySource.isNotEmpty &&
            querySource.last.isUser;
        final questions = direct
            ? recallQuestions(querySource.last.displayText)
            : const <Set<String>>[];
        final view = t.speakerHistory;
        final episode =
            direct &&
                view != null &&
                _clockRunning &&
                identical(querySource.last, view.messages.last)
            ? CutawayRecall.parse(
                querySource,
                view.speakerId,
                _timeService.clock,
              )
            : null;
        final skipCueLess =
            questions.isEmpty &&
            episode == null &&
            !shouldRetrieveRag(
              hasCues: ragHasCues(
                emotion: _characterEmotion,
                fixation: _relationshipService.activeFixation,
                hotJournalLine: t.ragHotJournalLine,
              ),
              reachingForQuote: reaching,
            );

        final packed = await _a.ragSources.sourceIds(
          guest: t.guestSpeaker,
          speaker: t.speakingCharacter,
        );
        final sourceIds = packed.sourceIds;
        debugPrint('[RAG:Chat] Memory source IDs: $sourceIds');

        final sessionScoped = packed.sessionScoped;

        final retrievalLimit = _activeGroup != null
            ? _members.groupRetrievalCount
            : _storageService.memorySettings.ragRetrievalCount;

        final thisChat = _session.currentSessionId ?? '';
        final List<RetrievedMemory> rawMemories;
        if (skipCueLess) {
          debugPrint('[RAG:Chat] Skipping memory retrieval — cue-less beat');
          rawMemories = const [];
        } else {
          final readable = packed.readableThisChat;
          final filter =
              readable.isNotEmpty &&
              sourceIds.any((id) => !readable.contains(id));
          // Reuse one vector search. Allow bounded headroom for Journal
          // exclusions even when no speaker projection is needed.
          final hasJournal =
              t.expandedJournalPositions.isNotEmpty ||
              t.journalCoverLines.isNotEmpty;
          final searchLimit = view != null
              ? 128
              : retrievalLimit == 0 || filter
              ? 9999
              : hasJournal
              ? retrievalLimit + 16
              : retrievalLimit;
          final asked = await _memoryService!.retrieve(
            queryText: queryMessages,
            sourceCharacterIds: sourceIds,
            currentSessionId: thisChat,
            inContextStart: _history.basePosition + t.droppedMessages,
            limit: searchLimit,
            sessionScopedCharacterIds: sessionScoped,
          );
          rawMemories = [
            for (final m in asked)
              if (!filter ||
                  m.sessionId != thisChat ||
                  readable.contains(m.characterId))
                m,
          ];
        }
        // Spend K on source windows only after authorization and Journal
        // overlap. A partially covered window can yield multiple runs.
        final uncovered = <RetrievedMemory>[];
        final key = view == null
            ? ''
            : _d.doors.cast().memory.keyFor(t.speakingCharacter);
        final group = _activeGroup?.id;
        var hidden = 0;
        var journalDeduped = 0;
        var eligible = 0;
        RetrievedMemory? personal;
        for (final hit in rawMemories) {
          // A check-in needs proof of the speaker's own experience even
          // when every neighbour is public. Never spend K on a generic
          // window merely because a check-in enabled the search.
          final personalWindow = episode != null &&
              hit.sessionId == thisChat && hit.characterId == key;
          if (episode != null && questions.isEmpty && !personalWindow) {
            hidden++;
            continue;
          }
          final safe = view == null
              ? hit
              : personalWindow
              ? null
              : await projectRecall(
                  hit,
                  view,
                  _history.basePosition,
                  group,
                  _d.services.db(),
                  key,
                );
          if ((_session.currentSessionId ?? '') != thisChat ||
              (view != null && view.sessionId != thisChat)) {
            return;
          }
          final rows = safe != null
              ? [safe]
              : view != null && (questions.isNotEmpty || personalWindow)
              ? witnessedQuestionRows(
                  hit,
                  view,
                  _history.basePosition,
                  packed.readableThisChat,
                )
              : const <RetrievedMemory>[];
          if (rows.isEmpty) {
            hidden++;
            continue;
          }
          final runs = dropCoveredRagWindows(
            RetrievedMemory.excludingPositions(
              rows,
              t.expandedJournalPositions,
              currentSessionId: thisChat,
            ),
            t.journalCoverLines,
          );
          if (runs.isEmpty) {
            journalDeduped++;
            continue;
          }
          // A hidden line can drive the window score. Its visible neighbours
          // must independently match before this window can spend a slot.
          if ((safe == null || episode != null) &&
              (questions.isEmpty || questionEvidence(runs, questions).isEmpty)) {
            if (personalWindow && view != null) {
              for (final row in runs) {
                final match = episode.match(row, view, _history.basePosition);
                if (match != null &&
                    (personal == null ||
                        match.positionStart > personal.positionStart)) {
                  personal = match;
                }
              }
            }
            hidden++;
            continue;
          }
          uncovered.addAll(runs);
          eligible++;
          if (retrievalLimit > 0 && eligible >= retrievalLimit) break;
        }
        var memories = questions.isEmpty
            ? capRagWindows(uncovered, reachingForQuote: reaching)
            : questionEvidence(uncovered, questions).take(eligible).toList();
        // One personal passage at most. Exact question evidence wins.
        if (personal != null && memories.isEmpty) {
          memories = [personal];
          eligible++;
          hidden--;
        }
        if (rawMemories.isNotEmpty) {
          debugPrint(
            '[RAG:Chat] Withheld $hidden, Journal covered $journalDeduped, '
            'selected ${memories.length} from $eligible eligible windows',
          );
        }

        if (skipCueLess) {
          t.ragReceipt = buildRagReceipt(
            found: 0,
            journalDeduped: 0,
            budgetTrimmed: 0,
            injected: const [],
            days: const {},
            currentSessionId: _session.currentSessionId ?? '',
            status: kRagReceiptSkippedNoCues,
          );
        } else if (_memoryService!.lastRetrieveError != null) {
          t.ragReceipt = buildRagReceipt(
            found: 0,
            journalDeduped: 0,
            budgetTrimmed: 0,
            injected: const [],
            days: const {},
            currentSessionId: _session.currentSessionId ?? '',
            status: kRagReceiptError,
          );
        } else if (rawMemories.isEmpty && !_memoryService!.isOperational) {
          t.ragReceipt = buildRagReceipt(
            found: 0,
            journalDeduped: 0,
            budgetTrimmed: 0,
            injected: const [],
            days: const {},
            currentSessionId: _session.currentSessionId ?? '',
            status: kRagReceiptNotOperational,
          );
        } else if (memories.isNotEmpty) {
          final contextSize = _storageService.backendSettings.promptContext(
            _storageService.backendSettings.contextSize,
          );
          final budgetFraction = _activeGroup != null
              ? (_members.groupMemoryBudgetPercent / 100.0)
              : 0.10;
          final memoryBudget = math.min(
            (contextSize * budgetFraction).round(),
            kRagMemoryBudgetCapTokens,
          );
          final sessionForStamps = _session.currentSessionId ?? '';
          final days = <RetrievedMemory, int?>{
            for (final m in memories)
              m: m.sessionId == sessionForStamps
                  ? storyDayAt(
                      _session.messages,
                      m.positionStart,
                      m.positionEnd,
                      basePosition: _history.basePosition,
                    )
                  : null,
          };
          final today = _clockRunning ? _timeService.dayCount : null;
          String lineFor(RetrievedMemory m) => formatRagLine(
            m.content,
            day: days[m],
            otherChat: m.sessionId != sessionForStamps,
            today: today,
          );
          final included = <RetrievedMemory>[];
          int usedTokens = 0;
          for (final m in memories) {
            final memTokens = (lineFor(m).length / 4).ceil();
            if (usedTokens + memTokens > memoryBudget && included.isNotEmpty) {
              debugPrint(
                '[RAG:Chat] ⚠ Trimmed ${memories.length - included.length} memories to fit budget ($memoryBudget tokens)',
              );
              break;
            }
            usedTokens += memTokens;
            included.add(m);
          }
          if (included.isNotEmpty) {
            String buildBlock(List<RetrievedMemory> mems) =>
                buildRagMemoriesBlock(
                  memories: mems,
                  currentSessionId: sessionForStamps,
                  days: days,
                  reachingForQuote: reaching,
                  today: today,
                );
            t.memoriesBlock = buildBlock(included);

            int memTokens = await _transcript.countTokens(t.memoriesBlock);
            while (memTokens > 0 &&
                (memTokens > memoryBudget ||
                    t.historyBudget - memTokens <= 0)) {
              included.removeLast();
              t.memoriesBlock = included.isEmpty ? '' : buildBlock(included);
              memTokens = t.memoriesBlock.isEmpty
                  ? 0
                  : await _transcript.countTokens(t.memoriesBlock);
            }
            if (memTokens > 0) {
              final rebudget = await _transcript.buildChatHistoryWithBudget(
                t.historyBudget - memTokens,
                depthLore: t.loreDepth,
                splitLatestTurn: true,
                transcript: t.scenarioContinueHistory,
                speakerHistory: t.speakerHistory,
              );
              t.history = rebudget.history;
              t.latestTurn = rebudget.latestTurn;
              t.droppedMessages = rebudget.droppedCount;
              debugPrint(
                '[RAG:Chat] ✅ Injecting ${included.length}/${memories.length} memories ($memTokens tokens real, budget: $memoryBudget)',
              );
            } else {
              debugPrint(
                '[RAG:Chat] ⚠ Dropped all ${memories.length} memories — no '
                'room inside the context budget this turn',
              );
            }
          }
          t.ragReceipt = buildRagReceipt(
            found: rawMemories.length,
            journalDeduped: journalDeduped,
            budgetTrimmed: memories.length - included.length,
            injected: chronologicalRagOrder(included, sessionForStamps),
            days: days,
            currentSessionId: sessionForStamps,
          );
        } else {
          debugPrint('[RAG:Chat] No relevant memories found for this turn');
          t.ragReceipt = buildRagReceipt(
            found: rawMemories.length,
            journalDeduped: journalDeduped,
            budgetTrimmed: 0,
            injected: const [],
            days: const {},
            currentSessionId: _session.currentSessionId ?? '',
          );
        }
      } catch (e) {
        debugPrint('[RAG:Chat] ✗ RAG retrieval failed: $e');
        t.ragReceipt = buildRagReceipt(
          found: 0,
          journalDeduped: 0,
          budgetTrimmed: 0,
          injected: const [],
          days: const {},
          currentSessionId: _session.currentSessionId ?? '',
          status: kRagReceiptError,
        );
      }
    } else if ((t.droppedMessages > 0 || _history.basePosition > 0) &&
        effectiveRagEnabled) {
      debugPrint(
        '[RAG:Chat] ⚠ ${t.droppedMessages} messages dropped but RAG not operational (service=${_memoryService != null}, operational=${_memoryService?.isOperational ?? false})',
      );
      t.ragReceipt = buildRagReceipt(
        found: 0,
        journalDeduped: 0,
        budgetTrimmed: 0,
        injected: const [],
        days: const {},
        currentSessionId: _session.currentSessionId ?? '',
        status: kRagReceiptNotOperational,
      );
    }
  }
}
