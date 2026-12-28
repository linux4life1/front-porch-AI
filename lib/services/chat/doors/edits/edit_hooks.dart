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

class EditCastHooks {
  const EditCastHooks({
    required this.guestBusy,
    required this.isGuestAuthored,
    required this.guestFor,
    required this.setStatus,
    required this.greetingIndex,
    required this.setGreetingIndex,
    required this.greetingOwner,
    required this.firstMessage,
    required this.invalidateGreetingEval,
    required this.stopIdleForDeletedChat,
    required this.stampGreetingIndex,
    required this.isOpeningGreetingChat,
    required this.seedGroupGreeting,
    required this.seedGreeting,
  });

  final bool Function() guestBusy;

  final bool Function(ChatMessage m) isGuestAuthored;

  final CharacterCard? Function(ChatMessage m) guestFor;

  final void Function(String? text, {bool isError}) setStatus;

  final int Function() greetingIndex;
  final void Function(int index) setGreetingIndex;

  final CharacterCard? Function() greetingOwner;

  final String Function(CharacterCard card, {String? greetingText}) firstMessage;

  final Future<void> Function() invalidateGreetingEval;
  final void Function() stopIdleForDeletedChat;
  final void Function(int index) stampGreetingIndex;

  final bool Function() isOpeningGreetingChat;

  final Future<void> Function(int index) seedGroupGreeting;

  final Future<void> Function({required CharacterCard card, required int index}) seedGreeting;
}
