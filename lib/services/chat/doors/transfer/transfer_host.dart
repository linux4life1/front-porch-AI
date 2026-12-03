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
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/growth_desk.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/journal_store.dart';
import 'package:front_porch_ai/services/chat/scene_guest_state.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class TransferHost {
  TransferHost({
    required this.db,
    required this.storage,
    required this.personas,
    required this.imageGen,
    required this.memory,
    required this.characters,
    required this.journalStore,
    required this.growthDesk,
    required this.sceneGuests,
    required this.sessions,
    required this.turn,
    required this.characterIdFor,
    required this.ragCharacterId,
    required this.invalidateGreetingEval,
    required this.reloadGroupRoster,
    required this.enterSceneGuestSilently,
    required this.loadActiveObjectives,
    required this.loadSpeakerObjectives,
    required this.graph,
    required this.setActiveCharacter,
    required this.deleteSessionQuietly,
  });

  final AppDatabase Function() db;
  final StorageService storage;
  final UserPersonaService personas;
  final ImageGenService? Function() imageGen;
  final MemoryService? Function() memory;
  final CharacterRepository? Function() characters;
  final JournalStore Function() journalStore;
  final GrowthDesk Function() growthDesk;

  final SceneGuestState sceneGuests;

  final SessionStore Function() sessions;

  final RealismGraph Function() graph;

  final TurnEngine Function() turn;

  final Future<void> Function() invalidateGreetingEval;

  final String Function(CharacterCard card) characterIdFor;

  final String Function() ragCharacterId;

  final Future<void> Function() reloadGroupRoster;

  final Future<void> Function(CharacterCard guest) enterSceneGuestSilently;

  final Future<void> Function() loadActiveObjectives;

  final Future<void> Function() loadSpeakerObjectives;

  final Future<void> Function(CharacterCard card) setActiveCharacter;

  final Future<void> Function(String sessionId) deleteSessionQuietly;
}
