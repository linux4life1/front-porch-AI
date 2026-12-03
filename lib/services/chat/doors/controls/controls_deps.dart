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

import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class ControlsDeps {
  ControlsDeps({
    required this.session,
    required this.storage,
    required this.personas,
    required this.db,
    required this.characters,
    required this.graph,
    required this.cast,
    required this.lanes,
    required this.turn,
    required this.engine,
    required this.send,
    required this.saveChat,
    required this.notify,
    required this.life,
  });

  final ChatSessionState session;
  final StorageService storage;

  final UserPersonaService personas;

  final AppDatabase Function() db;
  final CharacterRepository? Function() characters;

  final RealismGraph Function() graph;

  final CastDoor Function() cast;

  final LlmLanes lanes;

  final Listenable turn;

  final TurnEngine Function() engine;

  final SendSpine Function() send;
  final Future<void> Function() saveChat;

  final void Function() notify;

  final ChatLifetime life;
}
