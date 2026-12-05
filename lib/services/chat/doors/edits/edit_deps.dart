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
import 'package:front_porch_ai/services/chat/doors/edits/edit_hooks.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

export 'package:front_porch_ai/services/chat/doors/edits/edit_hooks.dart';

class EditDeps {
  EditDeps({
    required this.session,
    required this.view,
    required this.services,
    required this.characterIdFor,
    required this.saveChat,
    required this.notify,
    required this.engine,
    required this.send,
    required this.cast,
    required this.sessions,
    required this.prompts,
  });

  final ChatSessionState session;

  final EditsView view;
  final EditServices services;

  final String Function(CharacterCard card) characterIdFor;
  final Future<void> Function({bool replaceAll}) saveChat;

  final void Function() notify;

  final TurnEngine Function() engine;

  final SendSpine Function() send;
  final EditCastHooks cast;

  final SessionStore Function() sessions;

  final PromptAssembler Function() prompts;
}

class EditsView {
  const EditsView({
    required this.messages,
    required this.activeCharacter,
    required this.isGroupMode,
    required this.activeGroup,
    required this.groupCharacters,
    required this.observerMode,
    required this.greetingIndex,
    required this.isGenerating,
    required this.isSettlingTurn,
    required this.isEvaluatingRealism,
    required this.realismEnabled,
    required this.needsActive,
    this.realismEnabledForCard,
    this.needsActiveForCard,
  });

  final List<ChatMessage> Function() messages;
  final CharacterCard? Function() activeCharacter;
  final bool Function() isGroupMode;
  final GroupChat? Function() activeGroup;
  final List<CharacterCard> Function() groupCharacters;
  final bool Function() observerMode;
  final int Function() greetingIndex;
  final bool Function() isGenerating;
  final bool Function() isSettlingTurn;
  final bool Function() isEvaluatingRealism;
  final bool Function() realismEnabled;
  final bool Function() needsActive;

  final bool Function(CharacterCard card)? realismEnabledForCard;
  final bool Function(CharacterCard card)? needsActiveForCard;
}

class EditServices {
  const EditServices({
    required this.db,
    required this.storage,
    required this.personas,
    required this.graph,
    required this.history,
    required this.macroResolver,
    required this.objectives,
    required this.media,
    required this.lanes,
  });

  final AppDatabase Function() db;
  final StorageService Function() storage;
  final UserPersonaService Function() personas;

  final RealismGraph Function() graph;
  final SessionHistoryWindow Function() history;
  final MacroResolver Function() macroResolver;
  final ObjectivesDoor Function() objectives;
  final MediaDoor Function() media;

  final LlmLanes lanes;
}
