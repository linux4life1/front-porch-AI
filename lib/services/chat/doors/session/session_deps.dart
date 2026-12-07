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

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class SessionDeps {
  SessionDeps({required this.session, required this.services, required this.hooks, required this.notify});

  final ChatSessionState session;
  final SessionServices services;
  final SessionShellHooks hooks;

  final void Function() notify;
}

class SessionServices {
  const SessionServices({
    required this.db,
    required this.storage,
    required this.personas,
    required this.worlds,
    required this.macros,
    required this.characters,
    required this.groupRepository,
    required this.graph,
    required this.controls,
    required this.realism,
    required this.cast,
    required this.objectives,
    required this.media,
    required this.lorebook,
    required this.loreTimers,
    required this.expression,
    required this.clockReader,
    required this.clockWriter,
    required this.growthStore,
    required this.growthDesk,
    required this.journal,
    required this.porchImport,
    required this.birthdays,
    required this.chaos,
    required this.needsPass,
    required this.pocketsRewinds,
    required this.dance,
    required this.mood,
    required this.sceneMoves,
    required this.autoChat,
    required this.prompts,
    required this.turn,
  });

  final AppDatabase Function() db;
  final StorageService storage;
  final UserPersonaService personas;
  final WorldRepository worlds;
  final MacroResolver macros;
  final CharacterRepository? Function() characters;
  final GroupChatRepository? Function() groupRepository;

  final RealismGraph Function() graph;

  final ControlsDoor Function() controls;

  final RealismScope Function() realism;
  final CastDoor Function() cast;
  final ObjectivesDoor Function() objectives;
  final MediaDoor Function() media;
  final LorebookScanner Function() lorebook;
  final LorebookTimedEffects Function() loreTimers;
  final ExpressionService Function() expression;
  final StoryClockReader Function() clockReader;
  final StoryClockWriter Function() clockWriter;
  final GrowthStore Function() growthStore;
  final GrowthDesk Function() growthDesk;
  final JournalStore Function() journal;
  final PorchMemoryImportService Function() porchImport;
  final BirthdaySync Function() birthdays;
  final ChaosModeService Function() chaos;
  final NeedsPass Function() needsPass;
  final PocketsRewinds Function() pocketsRewinds;
  final RealismDance Function() dance;
  final MoodRegisters Function() mood;

  final SceneMoveState sceneMoves;

  final AutoChatBudget autoChat;

  final PromptAssembler Function() prompts;

  final TurnEngine Function() turn;
}

class SessionShellHooks {
  const SessionShellHooks({
    required this.characterIdFor,
    required this.ragCharacterId,
    required this.resetDirectorModeToDefault,
    required this.rekeyGroupStores,
    required this.setActiveCharacter,
    required this.setActiveGroup,
    required this.beginSessionLoad,
    required this.endSessionLoad,
  });

  final String Function(CharacterCard card) characterIdFor;

  final String Function() ragCharacterId;

  final void Function() resetDirectorModeToDefault;

  final Future<bool> Function() rekeyGroupStores;

  final Future<void> Function(CharacterCard? card) setActiveCharacter;
  final Future<void> Function(GroupChat group, {GroupChatRepository? groupRepo}) setActiveGroup;

  final void Function() beginSessionLoad;
  final void Function() endSessionLoad;
}
