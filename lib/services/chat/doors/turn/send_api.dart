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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServiceSend on ChatService {
  String? sendRefusal(String text, {bool withImage = false}) => sendSpine.gates.sendRefusal(text, withImage: withImage);

  String? get sendBusyReason => sendSpine.gates.busyReason;

  Future<void> sendMessage(String text, {Uint8List? imageBytes}) => sendSpine.sendMessage(text, imageBytes: imageBytes);
}

extension ChatServiceSendGates on ChatService {
  bool get isSendWaitingOnSettle => sendSpine.isSendWaitingOnSettle;

  PendingSkip? get pendingSkip => sendSpine.gates.pendingSkip;

  void answerSkip(SkipVerdict? verdict) => sendSpine.gates.answerSkip(verdict);

  set skipConfirmWebAsker(bool Function() connected) => sendSpine.gates.skipConfirmWebAsker = connected;
}

extension ChatServiceTurnFlow on ChatService {
  Future<void> triggerNextCharacter() => sendSpine.speakers.triggerNextCharacter();

  void setNextCharacter(CharacterCard character) => sendSpine.speakers.setNextCharacter(character);

  void queueSpeaker(CharacterCard character) => sendSpine.speakers.queueSpeaker(character);

  CharacterCard? get queuedSpeaker => sendSpine.speakers.queuedSpeaker;

  void clearQueuedSpeaker() => sendSpine.speakers.clearQueuedSpeaker();

  bool get chanceTimePendingTrigger => sendSpine.chanceReveal.chanceTimePendingTrigger;

  bool get hasPendingChaosEvent => sendSpine.chanceReveal.hasPendingChaosEvent;

  void consumeChanceTimeTrigger() => sendSpine.chanceReveal.consumeChanceTimeTrigger();

  bool get isAwaitingChanceTime => sendSpine.chanceReveal.isAwaitingChanceTime;

  bool requestManualChanceTime({String? memberId}) =>
      sendSpine.chanceReveal.requestManualChanceTime(memberId: memberId);

  String get chanceTimeSpeakerName => sendSpine.chanceReveal.chanceTimeSpeakerName;

  String? get webChanceTimeDisplay => sendSpine.chanceReveal.webChanceTimeDisplay;

  Future<void> acceptPendingChanceTime() => sendSpine.chanceReveal.acceptPendingChanceTime();

  void setSummary(String text) => sendSpine.recap.setSummary(text);

  void setSummaryPaused(bool paused) => sendSpine.recap.setSummaryPaused(paused);

  Future<void> forceSummaryUpdate() => sendSpine.recap.forceSummaryUpdate();
}
