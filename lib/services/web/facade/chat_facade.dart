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

import 'dart:io';
import 'dart:typed_data';

import 'package:front_porch_ai/services/image/comfy_gguf_city96_gate.dart' show withoutCity96Ask;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat/chat.dart';
import 'package:front_porch_ai/services/web/facade/chat_realism_read.dart';
import 'package:front_porch_ai/services/web/facade/chat_session_facade.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class ChatFacade {
  ChatFacade(this._chat, this._characters, this._personas, this._hub, this._groups, {File? Function(String name)? resolveSavedImage, LLMProvider? llm})
    : _resolveSavedImage = resolveSavedImage,
      _llm = llm;

  final LLMProvider? _llm;

  final File? Function(String name)? _resolveSavedImage;

  final ChatService _chat;

  ChatService get chat => _chat;
  final CharacterRepository _characters;
  final UserPersonaService? _personas;
  final StreamHub? _hub;
  final GroupChatRepository? _groups;

  late final ChatRealismRead _realism = ChatRealismRead(_chat);

  late final ChatSessionFacade _sessions = ChatSessionFacade(_chat, _characters, _notify, onSelectionChanged: _notifySelection);

  late final ChatStateSnapshot _snapshot = ChatStateSnapshot(_chat, _characters, _personas, _hub, _llm, _realism);

  late final ChatHistoryActions _history = ChatHistoryActions(_chat, _hub, _notify, resolveSavedImage: _resolveSavedImage);

  late final ChatPersonas _personaOps = ChatPersonas(_personas, _chat, _notify);

  Map<String, dynamic> state() => _snapshot.build();

  Map<String, dynamic>? contextBudget({int? index}) {
    final snap = index == null ? null : _chat.replyContextSnapshot(index);
    if (index != null && snap == null) return null;
    final texts = snap?.sections ?? _chat.lastPromptSections;
    final at = snap != null ? snap.assembledAt : _chat.promptBudgetAssembledAt;
    return {
      'contextLimit': snap?.contextLimit ?? _chat.contextSize,
      'source': snap != null ? 'reply' : _chat.promptBudgetSource.name,
      'assembledAt': at?.toIso8601String(),
      'innerLifeNote': ?_chat.innerLifePromptNote(snap),
      if (snap != null) 'textPruned': snap.sections.isEmpty,
      'droppedMessages': snap?.droppedMessages ?? _chat.promptDroppedMessages,
      'sections': [
        for (final e in (snap?.budget ?? _chat.lastPromptBudget).entries) {'label': e.key, 'tokens': e.value, 'text': texts[e.key] ?? ''},
      ],
    };
  }

  Future<Map<String, dynamic>> refreshContextBudget() async {
    await _chat.estimateContextBudgetNow();
    return contextBudget()!;
  }

  Future<Map<String, dynamic>> testToolCalling() async {
    await _chat.testToolCalling();
    return _chat.toolSupportJson;
  }

  Map<String, dynamic>? participantRealism(String participantId) => _realism.participantRealism(participantId);

  Future<bool> select(String characterId) async {
    final card = _characters.characters.where((c) => c.dbId == characterId).firstOrNull;
    if (card == null) return false;
    await _chat.setActiveCharacter(card);
    _notifySelection();
    return true;
  }

  Future<bool> loadOlderHistory() async {
    if (!_chat.hasOlderHistory) return false;
    await _chat.loadOlderHistory();
    _notify();
    return true;
  }

  Future<Map<String, dynamic>> searchTranscript(String query, {bool regex = false, bool caseSensitive = false}) async {
    final outcome = await _chat.findInTranscript(query, regexMode: regex, caseSensitive: caseSensitive);
    return {
      'bad': outcome.badPattern,
      'stale': outcome.stale,
      'capped': outcome.capped,
      'slow': outcome.tooSlow,
      'totalMessages': outcome.totalMessages,
      'matches': [
        for (final m in outcome.matches)
          {'messageIndex': m.messageIndex, 'region': m.region, 'occurrence': m.occurrenceInRegion, 'start': m.startInRegion, 'end': m.endInRegion},
      ],
    };
  }

  Future<bool> selectGroup(String groupId) async {
    final groups = _groups;
    if (groups == null) return false;
    final group = groups.getById(groupId);
    if (group == null) return false;
    await _chat.setActiveGroup(group, groupRepo: groups);
    _notifySelection();
    return true;
  }

  Future<bool> startFreshChat({String? characterId, String? groupId, required String personaId}) async {
    if (characterId != null && characterId.isNotEmpty) {
      final card = _characters.characters.where((c) => c.dbId == characterId).firstOrNull;
      if (card == null) return false;
      await _chat.startFreshChatWith(character: card, personaId: personaId);
    } else if (groupId != null && groupId.isNotEmpty) {
      final groups = _groups;
      if (groups == null) return false;
      final group = groups.getById(groupId);
      if (group == null) return false;
      await _chat.startFreshChatWith(group: group, groupRepo: groups, personaId: personaId);
    } else {
      return false;
    }
    _notifySelection();
    return true;
  }

  void send(String text, {Uint8List? imageBytes}) {
    withoutCity96Ask(() => _chat.sendMessage(text, imageBytes: imageBytes));
    _notify();
  }

  void stop() {
    _chat.stopGeneration();
    _notify();
  }

  void dismissGuestPicker() {
    _chat.dismissGuestPicker();
    _notify();
  }

  Future<void> answerPlaceMove(bool accept) async {
    if (accept) {
      await _chat.acceptPlaceMove();
    } else {
      _chat.declinePlaceMove();
    }
    _notify();
  }

  Future<void> acceptChanceTime() async {
    await _chat.acceptPendingChanceTime();
    _notify();
  }

  void cancelRealismEval() {
    _chat.cancelRealismEval();
    _notify();
  }

  Future<void> undoLastExit() async {
    await _chat.undoLastExit();
    _notify();
  }

  void setAutoPlay(bool on, {bool pause = false}) {
    if (on) {
      _chat.startAutoPlay();
    } else if (pause) {
      _chat.pauseAutoPlay();
    } else {
      _chat.stopAutoPlay();
    }
    _notify();
  }

  Future<void> setDirectorDelay(double seconds) async {
    await _chat.setSavedDirectorDelay(seconds);
    _notify();
  }

  Future<void> setDirectorTurnBudget(int turns) async {
    await _chat.setSavedDirectorTurnBudget(turns);
    _notify();
  }

  Future<void> setDirectorGoal(String text) async {
    await _chat.setDirectorGoal(text);
    _notify();
  }

  Future<void> setDirectorWhisper(String memberId, String text) async {
    await _chat.setDirectorWhisper(memberId, text);
    _notify();
  }

  Future<bool> setMemberAway(String memberId, {required bool away}) async {
    final changed = await _chat.setGroupMemberAway(memberId, away: away);
    if (changed) _notify();
    return changed;
  }

  void dismissStoppedReplyNotice() {
    _chat.dismissStoppedReplyNotice();
    _notify();
  }

  void skipObjectiveCheck() {
    _chat.skipObjectiveCheck();
    _notify();
  }

  void regenerate({String? critique, String? webQuery, String? wikiQuery, bool mainCharacter = false}) =>
      _history.regenerate(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery, mainCharacter: mainCharacter);

  Map<String, dynamic> tokenAlternatives(int index) => _chat.tokenAlternativesJson(index);

  String? pickTokenAlternative(int index, int place, String word) {
    final pick = _chat.tokenAltPick(index, place, word);
    if (pick.at == null) return pick.refusal;
    withoutCity96Ask(() => _chat.rewriteFromAlternative(index, pick.at!, word));
    _notify();
    return null;
  }

  String? lookupCommandBlock(String text) => _chat.lookupCommandBlock(text);

  String? get sendBusyReason => _chat.sendBusyReason;

  String? sendRefusal(String text, {bool withImage = false}) => _chat.sendRefusal(text, withImage: withImage);

  void continueGeneration() {
    withoutCity96Ask(_chat.continueGeneration);
    _notify();
  }

  Map<String, dynamic> variants(int messageIndex) => _history.variants(messageIndex);

  Future<void> selectVariant(int messageIndex, int variantIndex) => _history.selectVariant(messageIndex, variantIndex);

  void impersonate(String prefix) => _history.impersonate(prefix);

  Future<bool> reprocessNeeds(int index, String critique, {Set<String> onlyNeeds = const <String>{}}) =>
      _history.reprocessNeeds(index, critique, onlyNeeds: onlyNeeds);

  Future<FeelingsRescore> reprocessFeelings(int index) => _history.reprocessFeelings(index);

  Future<bool> revertNeedsReprocess(int index) => _history.revertNeedsReprocess(index);

  void swipe(int messageIndex, int direction, {String? critique}) => _history.swipe(messageIndex, direction, critique: critique);

  void edit(int index, String text) => _history.edit(index, text);

  void delete(int index) => _history.delete(index);

  void resolveImageReview(String? prompt) => _history.resolveImageReview(prompt);

  Future<String?> craftStudioPrompt(String subject, String instruction) => _history.craftStudioPrompt(subject, instruction);

  Future<bool> insertImage(String filename, {String prompt = ''}) => _history.insertImage(filename, prompt: prompt);

  void setAuthorNote(String note, {int? strength, bool? enabled}) => _history.setAuthorNote(note, strength: strength, enabled: enabled);

  Map<String, dynamic> chatLorebookRows() => _history.chatLorebookRows();

  Future<bool> setChatLorebook(dynamic rowsJson) => _history.setChatLorebook(rowsJson);

  Future<bool> setThemeOverrides(Map<String, dynamic> json) => _history.setThemeOverrides(json);

  List<String> lorePreview(String draft) => _history.lorePreview(draft);

  Future<bool> answerPromptPicker({String? preset, bool remember = false, bool askEveryChat = false}) async {
    if (_chat.activeGroup != null || _chat.activeCharacter == null) {
      return false;
    }
    await _chat.applyPromptSourceChoice(preset: preset, remember: remember, askEveryChat: askEveryChat);
    return true;
  }

  Future<bool> setPromptSource({String? source, bool? amendments}) => _chat.setPromptSource(source: source, amendments: amendments);

  List<Map<String, dynamic>> personas() => _personaOps.personas();

  Future<bool> setPersona(String id) => _personaOps.setPersona(id);

  Future<bool> setChatPersona(String id) => _personaOps.setChatPersona(id);

  Map<String, dynamic>? personaDetail(String id) => _personaOps.personaDetail(id);

  Future<bool> createPersona(Map<String, dynamic> f) => _personaOps.createPersona(f);

  Future<bool> updatePersona(String id, Map<String, dynamic> f) => _personaOps.updatePersona(id, f);

  Future<bool> deletePersona(String id) => _personaOps.deletePersona(id);

  ChatPersonas get personaOps => _personaOps;

  Future<List<Map<String, dynamic>>> sessions({String? characterId, String? groupId}) => _sessions.list(characterId: characterId, groupId: groupId);

  Future<String?> session({
    String? action,
    String? sessionId,
    List<String>? sessionIds,
    String? name,
    String? description,
    bool startReplacement = true,
  }) => _sessions.apply(
    action: action,
    sessionId: sessionId,
    sessionIds: sessionIds,
    name: name,
    description: description,
    startReplacement: startReplacement,
  );

  Future<String?> fork(int messageIndex) => _sessions.fork(messageIndex);

  String? get currentSessionId => _chat.currentSessionId;

  // Other tabs can still be showing the previous chat when selection commits.
  void _notifySelection() => _hub?.broadcast({'event': 'chat_updated', 'selectedSessionId': _chat.currentSessionId});

  void _notify() => _hub?.broadcastChatUpdate();
}
