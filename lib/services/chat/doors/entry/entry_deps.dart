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
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class EntryDeps {
  EntryDeps({
    required this.session,
    required this.sessions,
    required this.services,
    required this.shared,
    required this.notify,
  });

  final ChatSessionState session;

  final SessionStore Function() sessions;
  final EntryServices services;

  final SessionShellHooks shared;

  final void Function() notify;
}

class EntryServices {
  const EntryServices({
    required this.db,
    required this.storage,
    required this.personas,
    required this.worlds,
    required this.macros,
    required this.characters,
    required this.llmProvider,
    required this.graph,
    required this.controls,
    required this.realism,
    required this.snapshot,
    required this.mood,
    required this.chaos,
    required this.needsPass,
    required this.expression,
    required this.lorebook,
    required this.clockWriter,
    required this.growthDesk,
    required this.birthdays,
    required this.cast,
    required this.objectives,
    required this.media,
    required this.turn,
    required this.send,
    required this.sceneMoves,
  });

  final AppDatabase Function() db;
  final StorageService storage;
  final UserPersonaService personas;
  final WorldRepository worlds;
  final MacroResolver macros;
  final CharacterRepository? Function() characters;

  final LLMProvider? Function() llmProvider;

  final RealismGraph Function() graph;

  final ControlsDoor Function() controls;

  final RealismScope Function() realism;
  final RealismSnapshot Function() snapshot;
  final MoodRegisters Function() mood;
  final ChaosModeService Function() chaos;
  final NeedsPass Function() needsPass;
  final ExpressionService Function() expression;
  final LorebookScanner Function() lorebook;
  final StoryClockWriter Function() clockWriter;
  final GrowthDesk Function() growthDesk;
  final BirthdaySync Function() birthdays;
  final CastDoor Function() cast;
  final ObjectivesDoor Function() objectives;
  final MediaDoor Function() media;

  final TurnEngine Function() turn;

  final SendSpine Function() send;

  final SceneMoveState sceneMoves;
}
