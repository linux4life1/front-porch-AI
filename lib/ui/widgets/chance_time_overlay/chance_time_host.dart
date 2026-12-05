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

import 'package:front_porch_ai/services/services.dart';

abstract interface class ChanceTimeHost {
  void consumeTrigger();
  List<String> spinWheelEvents();
  String get speakerName;
  String resolve(String raw, String charName);
  Future<void> apply(String event, String charName);
}

class ChatChanceTimeHost implements ChanceTimeHost {
  const ChatChanceTimeHost(this.chat, {this.memberName});

  final ChatService chat;
  final String? memberName;

  @override
  void consumeTrigger() => chat.consumeChanceTimeTrigger();

  @override
  List<String> spinWheelEvents() => chat.spinWheelEvents(forName: memberName);

  @override
  String get speakerName => memberName ?? chat.chanceTimeSpeakerName;

  @override
  String resolve(String raw, String charName) => chat.resolveChanceTimeEvent(raw, charName);

  @override
  Future<void> apply(String event, String charName) => chat.applyChanceTimeResult(event, charName);
}
