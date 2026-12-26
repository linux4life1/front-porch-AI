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
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edits_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class PromptDeps {
  PromptDeps({required this.session, required this.services, required this.doors, required this.notify});

  final ChatSessionState session;
  final PromptServices services;
  final PromptDoors doors;

  final void Function() notify;
}

class PromptServices {
  const PromptServices({
    required this.db,
    required this.storage,
    required this.personas,
    required this.worlds,
    required this.kobold,
    required this.characters,
    required this.llmProvider,
    required this.memory,
    required this.zonosDeliveryReady,
    required this.lanes,
  });

  final AppDatabase Function() db;
  final StorageService storage;
  final UserPersonaService personas;
  final WorldRepository worlds;

  final KoboldService kobold;
  final CharacterRepository? Function() characters;
  final LLMProvider? Function() llmProvider;

  final MemoryService? Function() memory;

  final bool Function() zonosDeliveryReady;
  String get speechDirectionPrompt => storage.ttsSettings.speechDirectionPrompt(zonosReady: zonosDeliveryReady);
  final LlmLanes lanes;
}

class PromptDoors {
  const PromptDoors({
    required this.graph,
    required this.controls,
    required this.sessions,
    required this.media,
    required this.cast,
    required this.entry,
    required this.edits,
    required this.turn,
  });

  final RealismGraph Function() graph;

  final ControlsDoor Function() controls;

  final SessionStore Function() sessions;

  final MediaDoor Function() media;

  final CastDoor Function() cast;

  final EntryDoor Function() entry;

  final EditsDoor Function() edits;

  final TurnEngine Function() turn;
}
