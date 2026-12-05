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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/away_pulse_runner.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_collapse.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_controller.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_deps.dart';
import 'package:front_porch_ai/services/chat/doors/cast/director_stage.dart';
import 'package:front_porch_ai/services/chat/doors/cast/greeting_baseline.dart';
import 'package:front_porch_ai/services/chat/doors/cast/greeting_picker.dart';
import 'package:front_porch_ai/services/chat/doors/cast/guest_flow.dart';
import 'package:front_porch_ai/services/chat/doors/cast/guest_join.dart';
import 'package:front_porch_ai/services/chat/doors/cast/idle_autonomy.dart';
import 'package:front_porch_ai/services/chat/doors/cast/member_memory.dart';

export 'package:front_porch_ai/services/chat/doors/cast/away_pulse_runner.dart';
export 'package:front_porch_ai/services/chat/doors/cast/cast_collapse.dart';
export 'package:front_porch_ai/services/chat/doors/cast/cast_controller.dart';
export 'package:front_porch_ai/services/chat/doors/cast/cast_deps.dart';
export 'package:front_porch_ai/services/chat/doors/cast/director_stage.dart';
export 'package:front_porch_ai/services/chat/doors/cast/greeting_baseline.dart';
export 'package:front_porch_ai/services/chat/doors/cast/greeting_picker.dart';
export 'package:front_porch_ai/services/chat/doors/cast/guest_flow.dart';
export 'package:front_porch_ai/services/chat/doors/cast/guest_join.dart';
export 'package:front_porch_ai/services/chat/doors/cast/idle_autonomy.dart';
export 'package:front_porch_ai/services/chat/doors/cast/member_memory.dart';

class CastDoor {
  CastDoor(this._d);

  final CastDeps _d;

  late final CastController roster = CastController(this, _d);
  late final CastCollapse collapse = CastCollapse(this, _d);
  late final DirectorStage stage = DirectorStage(this, _d);
  late final GuestFlow guests = GuestFlow(this, _d);
  late final GuestJoin joins = GuestJoin(this, _d);
  late final GreetingPicker greetings = GreetingPicker(this, _d);
  late final GreetingBaseline baseline = GreetingBaseline(this, _d);
  late final AwayPulseRunner away = AwayPulseRunner(_d);
  late final IdleAutonomy idle = IdleAutonomy(_d);
  late final MemberMemory memory = MemberMemory(away, _d);

  String? entranceDirective;

  bool narrating = false;

  final DirectorScene directorScene = DirectorScene();

  bool sceneChanged(String? token) =>
      _d.life.disposed || _d.session.currentSessionId != token;

  List<ChatParticipant> get participants {
    if (_d.session.groupManager?.isActive ?? false) {
      final speakers = _d.send().speakers;
      return [
        for (final c in _d.session.groupCharacters)
          ChatParticipant(
            card: c, isHost: false, canQueue: speakers.canQueueSpeaker(c),
          ),
      ];
    }
    final host = _d.session.activeCharacter;
    return [
      if (host != null) ChatParticipant(card: host, isHost: true), for (final g in guests.state.cards)
        ChatParticipant(card: g, isHost: false, isSceneGuest: true),
    ];
  }
}
