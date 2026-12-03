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

import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/llm_provider.dart';

import 'send_spine.dart';

class SendGates {
  SendGates(this._s);

  final SendSpine _s;

  final SkipConfirmGate _skipGate = SkipConfirmGate();
  bool Function() _skipWebAsker = () => false;

  ChatSessionState get _session => _s.session;
  LLMProvider? get _llmProvider => _s.deps.services.llmProvider();
  SessionStore get _sessions => _s.sessions;
  CastDoor get _cast => _s.cast;
  bool get _isLoadingSession => _sessions.isLoadingSession;
  int get _chatSwitches => _sessions.chatSwitches;
  bool get isImporting => _s.deps.doors.importer().isImporting;
  bool get _entrancesInFlight => _s.entry.entrancesInFlight;
  SceneGuestState get _sceneGuest => _cast.guests.state;
  bool get isPhotoTurnInFlight => _s.media.photoTurnInFlight;
  bool get _isGenerating => _s.engine.progress.isGenerating;
  bool get _narrating => _cast.narrating;
  bool get _callMode => _s.controls.callMode;
  bool _sceneChanged(String? token) => _cast.sceneChanged(token);

  String? sendRefusal(String text, {bool withImage = false}) {
    final llm = _llmProvider;
    if (llm == null || !llm.hasManagedProcess) return null;
    final words = llm.koboldSpeedTest?.chatRefusal;
    if (words == null) return null;
    final lookup = parseLookupForce(text);
    final outbound = lookup.accepted ? lookup.userText : text;
    final command =
        !lookup.accepted && !withImage && outbound.trim().startsWith('/') && _s.deps.services.characters() != null;
    return command ? null : words;
  }

  String? get busyReason {
    if (_session.activeCharacter == null && _session.activeGroup == null) {
      return 'No chat is open.';
    }
    if (_isLoadingSession || _chatSwitches > 0) {
      return 'The chat is still opening.';
    }
    if (isImporting) return 'A chat import is still running.';
    if (_entrancesInFlight || _sceneGuest.busy) {
      return 'A character is still joining the scene.';
    }
    if (isPhotoTurnInFlight) return 'The last photo is still being read.';
    if (_isGenerating) return 'A reply is still being written.';
    if (_narrating) return 'The narrator is still setting the scene.';
    if (skipAsked) return kSkipAskPending;
    return null;
  }

  PendingSkip? get pendingSkip => _skipGate.pending;

  bool get skipAsked => _skipGate.pending != null;

  void answerSkip(SkipVerdict? verdict) {
    if (_skipGate.answer(verdict)) _s.notify();
  }

  set skipConfirmWebAsker(bool Function() connected) => _skipWebAsker = connected;

  Future<SkipVerdict?> askSkip(PendingSkip question, String? token) async {
    if (_callMode || (!_s.deps.life.chatScreenOpen && !_skipWebAsker())) {
      return null;
    }
    final answer = _skipGate.ask(question);
    _s.notify();
    void onChange() {
      if (_sceneChanged(token) && _skipGate.cancel()) _s.notify();
    }

    _s.deps.service.addListener(onChange);
    try {
      return await answer;
    } finally {
      _s.deps.service.removeListener(onChange);
    }
  }
}
