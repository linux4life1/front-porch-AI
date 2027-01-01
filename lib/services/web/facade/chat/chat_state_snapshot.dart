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

import '../../../chat/scenario_turn.dart';
import 'message_speech_ref.dart';

import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story/story.dart' show SlopCheck;
import 'package:front_porch_ai/services/chat/director/director.dart' show kDirectorQuickBeats;
import 'package:front_porch_ai/services/chat/scene/scene_backdrop.dart';
import 'package:front_porch_ai/services/chat/scene/scene_resolver.dart';
import 'package:front_porch_ai/services/web/facade/chat/chance_time_wire.dart';
import 'package:front_porch_ai/services/web/facade/chat/chat_card_look.dart';
import 'package:front_porch_ai/services/web/facade/chat/chat_message_chips.dart';
import 'package:front_porch_ai/services/web/facade/chat_realism_read.dart';
import 'package:front_porch_ai/ui/theme/appearance_options.dart';
import 'package:front_porch_ai/ui/theme/realism_colors.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

import 'milestone_wire.dart';

class ChatStateSnapshot {
  ChatStateSnapshot(this._chat, this._characters, this._personas, this._hub, this._llm, this._realism);

  final ChatService _chat;
  final CharacterRepository _characters;
  final StreamHub? _hub;
  final UserPersonaService? _personas;

  final LLMProvider? _llm;
  final ChatRealismRead _realism;

  Map<String, dynamic> build() {
    final activeChar = _chat.activeCharacter;
    final base = _chat.historyBasePosition;
    final messages = _chat.messages.asMap().entries.map((e) {
      final m = e.value;
      final md = m.activeMetadata;
      final chips = webMessageChips(_chat, md, e.key);
      String? imageName;
      String? imagePrompt;
      if (md != null && (md['is_generated_image'] == true || md['is_user_image'] == true)) {
        final ip = md['image_path'];
        if (ip is String) imageName = p.basename(ip);
        final pr = md['image_prompt'];
        if (pr is String && pr.isNotEmpty) imagePrompt = pr;
      }
      final bool? isDream = md?['is_dream'] == true ? true : null;
      return {
        'index': e.key,
        'rowKey': identityHashCode(m),
        'speechRef': ?messageSpeechRef(_chat.currentSessionId, m),
        'position': base + e.key,
        'sender': m.sender,
        'text': m.displayText,
        if (SlopCheck.isReply(m)) ...{'checkProse': true, 'slopSpeakerKey': _chat.slopSpeakerKey(m)},
        'isUser': m.isUser,
        if (m.isBotProse) 'botProse': true,
        if (m.isScenarioProse) 'scenarioProse': true,
        if (m.isScenarioProse && e.key == _chat.messages.length - 1 && !_chat.isTurnBusy)
          'castSuggestion': ?ScenarioTurn(_chat.sessionStore, m, _chat.sceneGuestCards).suggestedName,
        'isDream': ?isDream,
        'hasThinking': m.hasThinking,
        'thinkingContent': m.thinkingContent,
        'thinkingDurationMs': m.thinkingDurationMs,
        'swipeCount': m.swipes.length,
        'swipeIndex': m.swipeIndex,
        'characterId': m.characterId,
        'look': ?webCardLook(_chat, m),
        if (m.isDirectorNarration) 'isNarration': true,
        if (!m.isUser && md?[kReplyContextKey] is Map) 'hasContext': true,
        if (!m.isUser && md?[kTokenAltsKey] is List) 'hasTokenAlts': true,
        'chips': ?chips,
        'image': ?imageName,
        'imagePrompt': ?imagePrompt,
      };
    }).toList();

    final lorebook = <Map<String, dynamic>>[];
    final injectedLore = _chat.currentlyActiveLoreEntries();
    final chatLen = _chat.messages.length;
    void addEntries(Iterable<dynamic> entries, String prefix) {
      for (final entry in entries) {
        if (!entry.enabled) continue;
        lorebook.add({
          'key': entry.key,
          'name': prefix.isEmpty ? entry.displayName : '$prefix: ${entry.displayName}',
          'isTriggered': injectedLore.contains(entry) && !entry.constant,
          'constant': entry.constant,
          'remainingDepth': entry.remainingDepth,
          'stickyLeft': _chat.loreTimedEffects.stickyRemaining(entry, chatLen),
          'cooldownLeft': _chat.loreTimedEffects.cooldownRemaining(entry, chatLen),
        });
      }
    }

    addEntries(_chat.chatLorebook.entries, 'This chat');
    if (activeChar?.lorebook != null) {
      addEntries(activeChar!.lorebook!.entries, '');
    }
    if (_chat.isGroupMode) {
      addEntries(_chat.groupLorebookEntries, 'Group');
      for (final ch in _chat.groupCharacters) {
        if (ch.lorebook != null) addEntries(ch.lorebook!.entries, ch.name);
      }
    }

    return {
      'character': activeChar != null ? {'name': activeChar.name, 'id': activeChar.dbId} : null,
      'chatTitle': _chat.activeGroup?.name ?? activeChar?.name,
      'chatSlopCheck': _chat.chatSlopCheck,
      'chatSlopExceptions': _chat.slopExceptions.map((e) => e.toJson()).toList(),
      'sessionId': _chat.currentSessionId,
      'sessionName': _chat.sessionName,
      'messages': messages,
      'isGenerating': _chat.isGenerating || _chat.isImporting,
      'isSettlingTurn': _chat.isSettlingTurn,
      'isSendWaitingOnSettle': _chat.isSendWaitingOnSettle,
      'isLoadingSession': _chat.isLoadingSession,
      'isBackfillingHistory': _chat.isBackfillingHistory,
      'hasOlderHistory': _chat.hasOlderHistory,
      'isEvaluatingRealism': _chat.isEvaluatingRealism,
      'isCheckingCompletion': _chat.isCheckingCompletion,
      'isProcessingGreeting': _chat.isProcessingGreeting,
      'isVerifyingRealism': _chat.isVerifyingRealism,
      'realismEvalText': _chat.realismEvalStreamTextClean,
      'isGroupMode': _chat.isGroupMode,
      'groupId': _chat.activeGroup?.id,
      // Who the sidebar follows: the member speaking now, else the last reply's
      // speaker (desktop `ChatService.activeSpeaker` is the same rule).
      'activeSpeakerId': _chat.activeSpeaker?.id,
      'groupMembers': _chat.isGroupMode
          ? _chat.groupCharacters
                .map(
                  (c) => {
                    'name': c.name,
                    'charId': c.imagePath != null ? p.basenameWithoutExtension(c.imagePath!) : c.name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_'),
                    'hasAvatar': c.imagePath != null && c.imagePath!.isNotEmpty,
                    'dbId': c.dbId,
                  },
                )
                .toList()
          : null,
      'tokensPerSecond': _chat.tokensPerSecond,
      'tokensGenerated': _chat.tokensGenerated,
      'authorNote': _chat.authorNote,
      'authorNoteDepth': _chat.authorNoteStrength,
      'authorNoteEnabled': _chat.authorNoteEnabled,
      'summary': _chat.summary,
      'summaryLastIndex': _chat.summaryLastIndex,
      'summaryPaused': _chat.summaryPaused,
      'isSummaryGenerating': _chat.isSummaryGenerating,
      'greetingIndex': _chat.greetingIndex,
      'totalGreetings': () {
        final n = _chat.openingAllGreetings.length;
        return n < 1 ? 1 : n;
      }(),
      'userPersonaName': _personas?.persona.name ?? 'User',
      'lorebook': lorebook,
      'groupLorebookUnreadable': _chat.groupLorebookUnreadable,
      'chatWorldIds': _chat.chatWorldIds,
      'loreTokens': _chat.lastLoreTokens,
      'loreBudget': _chat.lastLoreBudget,
      'loreOverflow': _chat.lastLoreOverflow,
      'realism': _realism.snapshot(),
      'moodOnCharacter': _chat.realismAllowed ? _chat.appearance.moodOnCharacter.key : MoodOnCharacter.off.key,
      'moodDrama': _chat.appearance.moodDrama,
      'moodPaints': RealismColors.moodPaintsWire(),
      'expressionLabel': _chat.currentExpressionLabel,
      'absencePhrase': _chat.absenceBannerPhrase,
      'cast': _castJson(),
      'guestActivity': {
        'status': _chat.guestActivityStatus,
        'isError': _chat.guestActivityIsError,
        if (_chat.castDoor.guests.state.activityAtComposer) 'atComposer': true,
        'busy': _chat.isGuestBusy,
      },
      'regenerableHostBelowGuests': _chat.regenerableHostBelowGuestsIndex,
      'director': {
        'directing': _chat.observerMode,
        'autoPlay': _chat.autoPlayActive,
        'delaySeconds': _chat.observerMode ? _chat.savedDirectorDelay : null,
        'canRemoveMember': !_chat.isGroupMode || _chat.canRemoveCastMember,
        'beats': [for (final b in kDirectorQuickBeats) b.toJson()],
        'members': [
          for (final p in _chat.cast)
            if (_chat.isGroupMode && p.canQueue) p.name,
        ],
        'goal': _chat.directorGoal,
        'whispers': [
          for (final w in _chat.directorWhisperRows) {'id': w.id, 'name': w.name, 'text': w.text},
        ],
        'turnBudget': _chat.savedDirectorTurnBudget,
        'turnsLeft': _chat.autoChatTurnsLeft,
        'autoPlayPaused': _chat.autoPlayPaused,
        'narrating': _chat.isNarrating,
      },
      'exitUndo': _chat.exitUndoName == null ? null : {'name': _chat.exitUndoName, 'isUser': _chat.exitUndoIsUserStep},
      'stoppedReply': _chat.stoppedReplyNotice == null ? null : {'notice': _chat.stoppedReplyNotice, 'canRetry': _chat.canRetryStoppedReply},
      'pendingDetection': _chat.pendingGuestDetection?.name,
      'pendingMint': _chat.pendingPlaceMint == null
          ? null
          : {'name': _chat.pendingPlaceMint!.name, 'descriptor': _chat.pendingPlaceMint!.descriptor, 'settingName': _chat.pendingPlaceMint!.settingName},
      'pendingPlaceMove': _chat.pendingPlaceMove == null ? null : {'id': _chat.pendingPlaceMove!.id, 'name': _chat.pendingPlaceMove!.name},
      'pendingPicker': _chat.pendingGuestPickerFilter == null ? null : {'filter': _chat.pendingGuestPickerFilter, 'full': _chat.pendingGuestPickerFull},
      'chanceTime': {'pending': _chat.isAwaitingChanceTime, 'event': ?_chat.webChanceTimeDisplay, ...chanceTimeKindWire(_chat)},
      'imagePromptReview': ?_chat.pendingImagePromptReview,
      'pendingSkip': ?_chat.pendingSkip?.toJson(),
      'milestone': ?milestoneWire(_chat),
      'toolSupport': _chat.toolSupportJson,
      'themeOverrides': _chat.sessionThemeOverrides.toJson(),
      'scene': sceneWireFor(_chat),
      'sceneBackdrop': () {
        final backdrop = _chat.sceneBackdrop;
        if (backdrop == null) return null;
        return sceneBackdropWire(backdrop, condition: _chat.currentSegmentWeather?.condition.name);
      }(),
      'promptSource': ?_chat.promptSourceJson,
      'llmReady': _llm?.composerConnectionReady ?? true,
      'llmHint': ?_llm?.composerConnectionHint,
      'lookupSources': {'web': _chat.webSearchEnabled, 'wiki': _chat.wikiLookupAvailable},
    };
  }

  List<Map<String, dynamic>> _castJson() {
    final groupId = _chat.activeGroup?.id;
    final nextDbId = _chat.nextCharacter?.dbId;
    final queued = _chat.queuedSpeaker;
    final isGroup = _chat.isGroupMode;
    final placeholders = _placeholderCastIds(isGroup);
    return _chat.cast.map((p) {
      final card = p.card;
      final avatarUrl = (isGroup && groupId != null) ? '/api/groups/$groupId/members/${card.dbId}/avatar' : '/api/characters/${card.dbId}/avatar';
      return {
        'id': p.id,
        'dbId': card.dbId,
        'name': p.name,
        'isHost': p.isHost,
        'isLite': p.isLite,
        'realismEnabled': p.realismEnabled,
        'emotion': !p.realismEnabled ? null : (isGroup ? _chat.getEmotionForGroupCharacter(card) : _chat.characterEmotion),
        'isNext': card.dbId != null && card.dbId == nextDbId,
        'queued': identical(queued, card),
        if (!p.canQueue) 'canQueue': false,
        'presence': isGroup ? _chat.groupMemberPresence(p.id)?.name : null,
        'chaos': isGroup && !p.isLite ? _chat.chaosSwitchFor(p.id) : null,
        'hasAvatar': card.imagePath != null && card.imagePath!.isNotEmpty,
        'avatarUrl': avatarUrl,
        'placeholderPortrait': placeholders.contains(p.id),
      };
    }).toList();
  }

  Set<String> _placeholderCastIds(bool isGroup) {
    final ids = <String>{};
    final unknown = <Future<bool>>[];
    final epoch = _characters.coverEpoch;
    final library = isGroup ? const <String, CharacterCard>{} : _castLibrary();
    for (final p in _chat.cast) {
      final file = _castAvatarFile(p.card, isGroup, library);
      if (file == null) continue;
      final known = PlaceholderPortraitProbe.known(file, version: epoch);
      if (known == true) ids.add(p.id);
      if (known == null) {
        unknown.add(PlaceholderPortraitProbe.check(file, version: epoch));
      }
    }
    if (unknown.isNotEmpty) {
      Future.wait(unknown).then((found) {
        if (found.contains(true)) _hub?.broadcastChatUpdate();
      });
    }
    return ids;
  }

  File? _castAvatarFile(CharacterCard card, bool isGroup, Map<String, CharacterCard> library) {
    if (isGroup) {
      final path = card.imagePath;
      return path == null || path.isEmpty ? null : File(path);
    }
    return _characters.coverImageFileFor(library[card.dbId] ?? card);
  }

  Map<String, CharacterCard> _castLibrary() {
    final wanted = {
      for (final p in _chat.cast)
        if (p.card.dbId != null) p.card.dbId!,
    };
    final found = <String, CharacterCard>{};
    if (wanted.isEmpty) return found;
    for (final c in _characters.characters) {
      final id = c.dbId;
      if (id != null && wanted.contains(id)) {
        found[id] = c;
        if (found.length == wanted.length) break;
      }
    }
    return found;
  }
}
