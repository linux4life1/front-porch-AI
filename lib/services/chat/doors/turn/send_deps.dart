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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/doors/actions/actions_door.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/transfer/chat_importer.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class SendDeps {
  SendDeps({
    required this.session,
    required this.services,
    required this.doors,
    required this.service,
    required this.life,
    required this.notify,
  });

  final ChatSessionState session;
  final SendServices services;
  final SendDoors doors;

  final Listenable service;

  final ChatLifetime life;

  final void Function() notify;
}

class SendServices {
  const SendServices({
    required this.storage,
    required this.personas,
    required this.llmProvider,
    required this.characters,
  });

  final StorageService storage;

  final UserPersonaService personas;

  final LLMProvider? Function() llmProvider;

  final CharacterRepository? Function() characters;
}

class SendDoors {
  const SendDoors({
    required this.engine,
    required this.prompts,
    required this.graph,
    required this.controls,
    required this.sessions,
    required this.cast,
    required this.entry,
    required this.objectives,
    required this.media,
    required this.actions,
    required this.importer,
  });

  final TurnEngine Function() engine;

  final PromptAssembler Function() prompts;

  final RealismGraph Function() graph;

  final ControlsDoor Function() controls;

  final SessionStore Function() sessions;

  final CastDoor Function() cast;

  final EntryDoor Function() entry;

  final ObjectivesDoor Function() objectives;

  final MediaDoor Function() media;

  final ActionsDoor Function() actions;

  final ChatImporter Function() importer;
}
