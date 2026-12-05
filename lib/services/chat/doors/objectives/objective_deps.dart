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

import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class ObjectiveDeps {
  ObjectiveDeps({
    required this.session,
    required this.database,
    required this.personas,
    required this.storage,
    required this.characterIdFor,
    required this.saveChat,
    required this.proposal,
    required this.mood,
    required this.journal,
    required this.time,
    required this.maxSecondaryObjectives,
    required this.hooks,
  });

  final ChatSessionState session;

  final AppDatabase Function() database;
  final UserPersonaService Function() personas;
  final StorageService Function() storage;

  final String Function(CharacterCard card) characterIdFor;
  final Future<void> Function() saveChat;

  final ObjectiveProposal Function() proposal;
  final MoodRegisters Function() mood;
  final JournalStore Function() journal;
  final TimeService Function() time;

  final int maxSecondaryObjectives;
  final ObjectiveShellHooks hooks;

  AppDatabase get db => database();
}

class ObjectiveShellHooks {
  const ObjectiveShellHooks({
    required this.objectivesActive,
    required this.nextSpeaker,
    required this.hasChatModel,
    required this.pendingMetadata,
    required this.historyBase,
    required this.realismActiveThisMode,
    required this.setStatus,
    required this.zeroSessionFlags,
    required this.groupRepository,
    required this.rebindToday,
    required this.clearToday,
    required this.holdToday,
    required this.releaseToday,
    required this.revertToday,
  });

  final bool Function() objectivesActive;

  final CharacterCard? Function() nextSpeaker;

  final bool Function() hasChatModel;

  final Map<String, dynamic> Function() pendingMetadata;

  final int Function() historyBase;

  final bool Function() realismActiveThisMode;

  final void Function(String text) setStatus;

  final void Function() zeroSessionFlags;
  final GroupChatRepository? Function() groupRepository;

  final Future<void> Function() rebindToday;
  final void Function() clearToday;

  final Future<void> Function(String id) holdToday;

  final Future<void> Function(String objectiveId) releaseToday;

  final Future<void> Function(Map<dynamic, dynamic> entry) revertToday;
}
