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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edit_deps.dart';
import 'package:front_porch_ai/services/chat/doors/edits/regen_tail.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';

import '../turn/cutaway_turn.dart';

class RegenController {
  RegenController(this._d);

  final EditDeps _d;
  late final RegenTail _tail = RegenTail(_d);

  ChatSessionState get _session => _d.session;
  EditServices get _s => _d.services;
  late final RealismScope _scope = _s.graph().scope;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _realismEnabled => _scope.realismEnabled();
  bool get _realismEvalCancelled => _d.services.graph().evalStatus.cancelled;
  set _realismEvalCancelled(bool on) => _d.services.graph().evalStatus.cancelled = on;
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  TimeService get _timeService => _scope.time();

  String _getCharacterIdFromCard(CharacterCard c) => _d.characterIdFor(c);
  CharacterCard? _resolveGroupSpeakerForMessage(ChatMessage msg) => resolveGroupSpeakerForMessage(_groupCharacters, msg);
  bool _isGuestAuthoredMessage(ChatMessage m) => _d.cast.isGuestAuthored(m);
  void _restoreRealismStateForSpeaker(ChatMessage msg) => _s.graph().restores.forSpeaker(msg);
  Future<void> _saveChat({bool replaceAll = false}) => _d.saveChat(replaceAll: replaceAll);
  void notifyListeners() => _d.notify();

  int? get hostBelowGuestsIndex {
    if (_activeGroup != null || _session.messages.isEmpty) return null;
    if (!_isGuestAuthoredMessage(_session.messages.last)) return null;
    for (int i = _session.messages.length - 1; i >= 0; i--) {
      final m = _session.messages[i];
      if (m.isUser || m.sender == 'System') return null;
      if (!_isGuestAuthoredMessage(m)) return i;
    }
    return null;
  }

  Future<void> regenerateMainCharacter({String? critique, String? webQuery, String? wikiQuery}) async {
    if (_session.messages.isEmpty || _d.cast.guestBusy()) return;
    if (!await _d.engine().stops.yieldSettlingTurn()) return;
    _d.engine().bumpMemoryEpoch();
    if (await _d.engine().entry.abortIfBackendDown()) return;

    int hostIndex = -1;
    for (int i = _session.messages.length - 1; i >= 0; i--) {
      final m = _session.messages[i];
      if (m.isUser || m.sender == 'System') {
        return; // user/System tail — nothing to regen
      }
      if (m.activeMetadata?['is_dream'] == true || m.activeMetadata?['is_chance_time_narration'] == true) {
        return;
      }
      if (!_isGuestAuthoredMessage(m)) {
        hostIndex = i;
        break;
      }
    }
    if (hostIndex < 0) return; // only guest messages present — no host to regen

    if (hostIndex == _session.messages.length - 1) {
      await regenerateLastMessage(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery);
      return;
    }

    String userText = '';
    String typedText = '';
    for (int i = hostIndex - 1; i >= 0; i--) {
      if (_session.messages[i].isUser) {
        userText = _session.messages[i].promptText;
        typedText = AtMentionText.routingText(_session.messages[i]);
        break;
      }
    }

    _session.messages.removeRange(hostIndex + 1, _session.messages.length);
    await _saveChat(replaceAll: true);
    notifyListeners();
    await regenerateLastMessage(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery);
    await _d.send().handoff.maybeRunSceneGuestChimeIns(userText: userText, typedText: typedText);
  }

  String? groupReplayRefusal(ChatMessage message) {
    final deps = _d.engine().deps;
    if (_activeGroup == null || _isGuestAuthoredMessage(message) ||
        !deps.services.storage.memorySettings.groupPresenceContextEnabled) {
      return null;
    }
    final speaker = _resolveGroupSpeakerForMessage(message);
    if (speaker == null) return 'Cannot identify the original speaker.';
    if (!deps.doors.cast().memory.speakerVisibility(speaker).last) {
      return 'Restore the hidden reply before rewriting it.';
    }
    return null;
  }

  Future<void> regenerateLastMessage({String? critique, String? webQuery, String? wikiQuery}) async {
    if (_session.messages.isEmpty || _d.cast.guestBusy()) return;
    if (!await _d.engine().stops.yieldSettlingTurn()) return;
    _d.engine().bumpMemoryEpoch();
    _d.engine().progress.holdPostGenerating();
    try {
      await _regenerateLastMessageHeld(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery);
    } catch (e) {
      _s.graph().clockWriter.restoreCapturedThroughReader();
      rethrow;
    } finally {
      _s.graph().relationship.suppressNextTrustTick = false;
      _s.graph().relationship.skipTrustDriftForReplay = false;
      _session.groupManager?.endRegeneration();
      _d.engine().progress.releasePostGenerating();
      _d.engine().stops.clearPostGenAbortFlags();
      if (_session.messages.lastOrNull?.isPrivateCutaway != true) _s.graph().clockReader.applyTipClock();
      notifyListeners();
    }
  }

  Future<void> _regenerateLastMessageHeld({String? critique, String? webQuery, String? wikiQuery}) async {
    if (await _d.engine().entry.abortIfBackendDown()) return;

    final failedSpeaker = await _tail.dropFailedTurnLeftovers();

    if (!_session.messages.last.isUser &&
        _session.messages.last.sender != 'System' &&
        _session.messages.last.activeMetadata?['is_dream'] != true &&
        _session.messages.last.activeMetadata?['is_chance_time_narration'] != true) {
      final refusal = groupReplayRefusal(_session.messages.last);
      if (refusal != null) {
        _d.cast.setStatus(refusal, isError: true);
        return;
      }
      final tip = _session.messages.last;
      if (_activeGroup != null && tip.isPrivateCutaway) {
        final actor = _resolveGroupSpeakerForMessage(tip);
        final beat = AwayBeat.read(tip);
        if (actor == null || beat == null) return;
        final engine = _d.engine();
        final progress = engine.progress;
        final epoch = progress.generationEpoch;
        progress.isGenerating = true;
        progress.generationProgress = 0;
        progress.tokensGenerated = 0;
        progress.generationStartTime = DateTime.now();
        progress.generationPhase = GenerationPhase.preparing;
        notifyListeners();
        try {
          await CutawayTurn(engine).write(actor, beat, original: tip);
        } finally {
          if (epoch == progress.generationEpoch) {
            progress.isGenerating = false;
            progress.cancelRequested = false;
            progress.generationPhase = GenerationPhase.idle;
            progress.generationStartTime = null;
          }
        }
        return;
      }
      final lastMsg = _session.messages.removeLast();
      final regenGuest = _d.cast.guestFor(lastMsg);
      if (regenGuest == null && _isGuestAuthoredMessage(lastMsg)) {
        _session.messages.add(lastMsg); // put it back untouched
        notifyListeners();
        _d.cast.setStatus('Can’t regenerate "${lastMsg.sender}" — they have left the scene.', isError: true);
        return;
      }
      final rejectedSwipeIndex = lastMsg.swipeIndex;
      Map<String, dynamic>? preservedRejectedMeta;
      if (rejectedSwipeIndex >= 0) {
        if (rejectedSwipeIndex < lastMsg.swipeMetadata.length && lastMsg.swipeMetadata[rejectedSwipeIndex] != null) {
          preservedRejectedMeta = Map<String, dynamic>.from(lastMsg.swipeMetadata[rejectedSwipeIndex]!);
        } else if (lastMsg.activeMetadata != null) {
          preservedRejectedMeta = Map<String, dynamic>.from(lastMsg.activeMetadata!);
        }
      }
      notifyListeners();

      CharacterCard? regenSpeakerCard;
      String regenSpeakerSid = '';
      if (_activeGroup != null && regenGuest == null) {
        regenSpeakerCard = _resolveGroupSpeakerForMessage(lastMsg);
        if (regenSpeakerCard != null) {
          regenSpeakerSid = _getCharacterIdFromCard(regenSpeakerCard);
        }
      }

      if (regenSpeakerCard != null) {
        _session.groupManager?.beginRegeneration(regenSpeakerCard);
      }

      if (regenGuest == null) {
        await _s.objectives().revertTurn(lastMsg);
        _s.graph().pocketsRewinds.restoreFromStamp(lastMsg, after: false);
      }

      _s.graph().clockWriter.rewindClockToPreReply(lastMsg);

      if (!_s.graph().regenBaseline.revert(lastMsg: lastMsg, regenGuest: regenGuest, regenSpeakerCard: regenSpeakerCard, regenSpeakerSid: regenSpeakerSid)) {
        _session.messages.add(lastMsg);
        _s.graph().clockWriter.restoreCapturedThroughReader();
        _restoreRealismStateForSpeaker(lastMsg);
        _s.graph().pocketsRewinds.restoreFromStamp(lastMsg, after: true);
        return;
      }
      if (_activeGroup != null) InnerLifeDays.restore(_scope, lastMsg, before: true, except: regenSpeakerSid);
      final skipMeta = {...?preservedRejectedMeta, ...?lastMsg.activeMetadata};
      final longSkip = (skipMeta[kLongSkipMinutesMeta] as num?)?.toInt() ?? 0;
      if (longSkip > 0) LongSkipSettle(_s.graph().scope).settle();

      _s.graph().timeline.invalidateFrom(persistMessagePosition(base: _s.history().basePosition, index: _session.messages.length));

      if (!lastMsg.isScenarioProse &&
          _realismEnabled && _activeGroup == null && regenGuest == null) {
        if (!await _d.engine().replay.replayRegenJudges(lastMsg)) return;
      }

      Map<String, int>? regenPreTurn;
      if (!lastMsg.isScenarioProse &&
          _activeGroup == null && regenGuest == null) {
        regenPreTurn = _pendingRealismMetadata?['needs_pre_turn_vector'] as Map<String, int>?;

        _pendingRealismMetadata ??= {};
        if (_realismEnabled) {
          _pendingRealismMetadata!['emotion_label'] = _scope.emotion();
        }
        _pendingRealismMetadata!['realism_state'] = _s.graph().snapshot.capture(preTurn: regenPreTurn);

        if (_realismEvalCancelled) {
          _session.messages.add(lastMsg);
          _s.graph().clockReader.applyTipClock();
          _restoreRealismStateForSpeaker(lastMsg);
          _s.graph().pocketsRewinds.restoreFromStamp(lastMsg, after: true);
          _pendingRealismMetadata = null;
          _realismEvalCancelled = false;
          notifyListeners();
          await _saveChat();
          return;
        }
      }

      _s.graph().expression.invalidateOnnxCacheForNewResponse();

      final skipTo = lastMsg.activeMetadata?['time_skip_to'] as String? ?? preservedRejectedMeta?['time_skip_to'] as String?;
      if (skipTo != null && skipTo.isNotEmpty) {
        _pendingRealismMetadata ??= {};
        _pendingRealismMetadata!['time_skip_to'] = skipTo;
        final passed = lastMsg.activeMetadata?['time_passed'] as String? ?? preservedRejectedMeta?['time_passed'] as String? ?? _timeService.bodyTimeLabel;
        if (passed != null && passed.isNotEmpty) {
          _pendingRealismMetadata!['time_passed'] = passed;
        }
        _timeService.reclaimSkipOwnership();
      }
      final skipped = longSkip > 0 || (skipTo ?? '').isEmpty ? longSkip : (skipMeta[kSkipMinutesMeta] as num?)?.toInt() ?? 0;
      if (skipped > 0) {
        final slept = skipMeta[kSkipSleptMeta] == true;
        _timeService.renoteSkip(skipped, to: skipTo, slept: slept);
      }

      final preGenLen = _session.messages.length;
      _s.media().armForcedLookup(webQuery: webQuery, wikiQuery: wikiQuery);
      await _d.engine().generate(
        GenerationMode.normal,
        directUserSend: true,
        replayingReply: true,
        guestSpeaker: regenGuest,
        forceSpeaker: regenSpeakerCard,
        regenCritique: RegenCritiqueInjection.fragment(spokenText: lastMsg.displayText, reason: critique ?? ''),
      );

      await _tail.mergeOrRestore(
        lastMsg: lastMsg,
        regenGuest: regenGuest,
        preservedRejectedMeta: preservedRejectedMeta,
        rejectedSwipeIndex: rejectedSwipeIndex,
        preGenLen: preGenLen,
      );
    } else if (_session.messages.last.isUser) {
      await _d.send().tryAgain.answerTrailingUserLine(webQuery: webQuery, wikiQuery: wikiQuery, forceSpeaker: failedSpeaker);
    }
  }
}
