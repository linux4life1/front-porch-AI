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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edits_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

typedef CastEntrances = Map<String, ({String text, bool creative})>;

class CastDeps {
  CastDeps({
    required this.session,
    required this.storage,
    required this.personas,
    required this.macros,
    required this.database,
    required this.characters,
    required this.groupRepository,
    required this.imageGen,
    required this.graph,
    required this.realism,
    required this.evals,
    required this.snapshot,
    required this.dance,
    required this.judges,
    required this.mood,
    required this.clockWriter,
    required this.chaos,
    required this.evalEngine,
    required this.journal,
    required this.growthStore,
    required this.growthDesk,
    required this.objectives,
    required this.prompts,
    required this.turn,
    required this.send,
    required this.edits,
    required this.tts,
    required this.lanes,
    required this.life,
    required this.characterIdFor,
    required this.saveChat,
    required this.notify,
    required this.hooks,
  });

  final ChatSessionState session;
  final StorageService storage;
  final UserPersonaService personas;
  final MacroResolver macros;
  final AppDatabase Function() database;
  final CharacterRepository? Function() characters;
  final GroupChatRepository? Function() groupRepository;
  final ImageGenService? Function() imageGen;

  final RealismGraph Function() graph;

  final RealismScope Function() realism;
  final RealismEvals Function() evals;
  final RealismSnapshot Function() snapshot;
  final RealismDance Function() dance;
  final RealismJudges Function() judges;
  final MoodRegisters Function() mood;
  final StoryClockWriter Function() clockWriter;
  final ChaosModeService Function() chaos;
  final LlmEvalEngine Function() evalEngine;
  final JournalStore Function() journal;
  final GrowthStore Function() growthStore;
  final GrowthDesk Function() growthDesk;
  final ObjectivesDoor Function() objectives;

  final PromptAssembler Function() prompts;

  final TurnEngine Function() turn;

  final SendSpine Function() send;

  final EditsDoor Function() edits;

  final TtsService? Function() tts;

  final LlmLanes Function() lanes;

  final ChatLifetime life;

  final String Function(CharacterCard card) characterIdFor;
  final Future<void> Function() saveChat;

  final void Function() notify;
  final CastShellHooks hooks;

  AppDatabase get db => database();
}

class CastShellHooks {
  const CastShellHooks({
    required this.directing,
    required this.setObserverMode,
    required this.nextCharacter,
    required this.reloadGroupRoster,
    required this.addToGroup,
    required this.removeFromGroup,
    required this.forkToGroup,
    required this.forgetMember,
    required this.setActiveCharacter,
    required this.loadSession,
    required this.ragCharacterId,
    required this.parseJsonMap,
    required this.selectGreeting,
    required this.openingAllGreetings,
    required this.resolvedOpeningGreetings,
    required this.guestDirector,
    required this.mintLlm,
  });

  final bool Function() directing;
  final void Function(bool on) setObserverMode;
  final CharacterCard? Function() nextCharacter;
  final Future<void> Function() reloadGroupRoster;
  final Future<bool> Function(CharacterCard card, GroupChatRepository repo, {bool asLite}) addToGroup;
  final Future<bool> Function(CharacterCard card, GroupChatRepository repo) removeFromGroup;
  final Future<GroupChat?> Function(
    List<CharacterCard> additional,
    GroupChatRepository repo, {
    CastEntrances entrances,
    Set<String> liteArrivalKeys,
  })
  forkToGroup;

  final void Function(String memberId) forgetMember;

  final Future<void> Function(CharacterCard card) setActiveCharacter;
  final Future<void> Function(String sessionId) loadSession;

  final String Function() ragCharacterId;
  final Map<String, String> Function(String? json) parseJsonMap;

  final Future<void> Function(int index) selectGreeting;
  final List<String> Function() openingAllGreetings;
  final List<String> Function() resolvedOpeningGreetings;

  final SceneGuestDirector Function() guestDirector;

  final LLMService? Function() mintLlm;
}
