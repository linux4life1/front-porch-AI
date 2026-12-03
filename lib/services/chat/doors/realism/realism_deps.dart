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
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edits_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class RealismDeps {
  RealismDeps({
    required this.session,
    required this.services,
    required this.doors,
    required this.life,
    required this.notify,
  });

  final ChatSessionState session;
  final RealismServices services;
  final RealismDoors doors;

  final ChatLifetime life;

  final void Function() notify;
}

class RealismServices {
  const RealismServices({
    required this.db,
    required this.storage,
    required this.personas,
    required this.worlds,
    required this.macros,
    required this.kobold,
    required this.characters,
    required this.memory,
    required this.llmProvider,
    required this.maxSecondaryObjectives,
    required this.evalStagger,
    required this.lanes,
  });

  final AppDatabase Function() db;
  final StorageService storage;
  final UserPersonaService personas;
  final WorldRepository worlds;
  final MacroResolver macros;

  final KoboldService kobold;
  final CharacterRepository? Function() characters;
  final MemoryService? Function() memory;
  final LLMProvider? Function() llmProvider;

  final int maxSecondaryObjectives;

  final Duration evalStagger;

  final LlmLanes lanes;
}

class RealismDoors {
  const RealismDoors({
    required this.cast,
    required this.entry,
    required this.edits,
    required this.objectives,
    required this.sessions,
    required this.controls,
    required this.prompts,
    required this.turn,
    required this.send,
  });

  final CastDoor Function() cast;
  final EntryDoor Function() entry;
  final EditsDoor Function() edits;
  final ObjectivesDoor Function() objectives;

  final SessionStore Function() sessions;

  final ControlsDoor Function() controls;

  final PromptAssembler Function() prompts;

  final TurnEngine Function() turn;

  final SendSpine Function() send;
}
