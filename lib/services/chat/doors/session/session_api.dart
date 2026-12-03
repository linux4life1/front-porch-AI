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
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';

import 'today_sentence.dart';

typedef ChatServiceTodaySentence = TodayLine;

extension ChatServiceSessionState on ChatService {
  bool get isLoadingSession => sessionStore.isLoadingSession;

  String? get parentSessionId => sessionStore.parentSessionId;
  int? get forkIndex => sessionStore.forkIndex;
  String? get sessionName => sessionStore.sessionName;
  String? get sessionDescription => sessionStore.sessionDescription;

  String? get absencePhrase => sessionStore.absencePhrase;

  String? selectedLookFor(String characterId) => sessionStore.selectedLookFor(characterId);

  Future<void> setLookForCharacter(String characterId, String? lookId) =>
      sessionStore.setLookForCharacter(characterId, lookId);
}

extension ChatServiceSessionStateSave on ChatService {
  Future<void> flushPendingSaves() => sessionStore.save();
}

extension ChatServiceSessionLoad on ChatService {
  Future<List<Map<String, dynamic>>> getSessionsForId(String charId) => sessionStore.loader.getSessionsForId(charId);

  Future<List<Map<String, dynamic>>> getSessions() => sessionStore.loader.getSessions();

  Future<void> startNewChat({String? personaId}) => sessionStore.loader.startNewChat(personaId: personaId);

  Future<void> loadSession(String sessionId) => sessionStore.loader.loadSession(sessionId);
}

extension ChatServiceSessionWindow on ChatService {
  bool get isBackfillingHistory => sessionStore.window.isBackfillingHistory;
  bool get hasOlderHistory => sessionStore.window.hasOlderHistory;

  Future<bool> hasMultipleSavedSessions(CharacterCard card) => sessionStore.window.hasMultipleSavedSessions(card);

  Future<void> loadOlderHistory({int count = kSessionOlderPage}) =>
      sessionStore.hydrator.loadOlderHistory(count: count);
}

extension ChatServiceFind on ChatService {
  Future<ChatFindOutcome> findInTranscript(String query, {bool regexMode = false, bool caseSensitive = false}) =>
      sessionStore.window.findInTranscript(query, regexMode: regexMode, caseSensitive: caseSensitive);

  Future<int> countAllMessages() => sessionStore.window.countAllMessages();
}

extension ChatServiceSessionManage on ChatService {
  Future<void> startFreshChatWith({
    CharacterCard? character,
    GroupChat? group,
    GroupChatRepository? groupRepo,
    required String personaId,
  }) => sessionStore.prep.startFreshChatWith(
    character: character,
    group: group,
    groupRepo: groupRepo,
    personaId: personaId,
  );

  Future<void> persistSessionPersona() => sessionStore.prep.persistSessionPersona();
}

extension ChatServiceSessionFork on ChatService {
  Future<void> refreshChatWorlds() => sessionStore.forker.refreshChatWorlds();

  Future<void> renameSession(String sessionId, String name) => sessionStore.forker.renameSession(sessionId, name);

  Future<void> updateSessionDescription(String sessionId, String description) =>
      sessionStore.forker.updateSessionDescription(sessionId, description);

  Future<void> forkFromMessage(int messageIndex) => sessionStore.forker.forkFromMessage(messageIndex);
}

extension ChatServiceToday on ChatService {
  String? get todayObjectiveId => sessionStore.today.todayObjectiveId;
}
