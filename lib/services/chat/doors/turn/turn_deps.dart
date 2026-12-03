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

import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/transfer/chat_importer.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class TurnDeps {
  TurnDeps({required this.session, required this.services, required this.doors, required this.notify});

  final ChatSessionState session;
  final TurnServices services;
  final TurnDoors doors;

  final void Function() notify;
}

class TurnServices {
  const TurnServices({
    required this.storage,
    required this.personas,
    required this.kobold,
    required this.llmProvider,
    required this.tts,
    required this.memory,
    required this.lanes,
  });

  final StorageService storage;
  final UserPersonaService personas;

  final KoboldService kobold;
  final LLMProvider? Function() llmProvider;
  final TtsService? Function() tts;

  final MemoryService? Function() memory;

  final LlmLanes lanes;
}

class TurnDoors {
  const TurnDoors({
    required this.graph,
    required this.prompts,
    required this.controls,
    required this.sessions,
    required this.cast,
    required this.entry,
    required this.objectives,
    required this.media,
    required this.importer,
    required this.send,
  });

  final RealismGraph Function() graph;

  final PromptAssembler Function() prompts;

  final ControlsDoor Function() controls;

  final SessionStore Function() sessions;

  final CastDoor Function() cast;

  final EntryDoor Function() entry;
  final ObjectivesDoor Function() objectives;

  final MediaDoor Function() media;

  final ChatImporter Function() importer;

  final SendSpine Function() send;
}
