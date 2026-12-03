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

import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';

import 'entry_deps.dart';

class EntryCover {
  EntryCover(this._d);

  final EntryDeps _d;

  SessionStore get _store => _d.sessions();

  void beginSessionLoad() {
    if (_store.isLoadingSession) return;
    _store.isLoadingSession = true;
    _d.notify();
  }

  void endSessionLoad() {
    if (!_store.isLoadingSession) return;
    _store.isLoadingSession = false;
    _d.notify();
  }

  Future<void> waitForTurnToSettle() async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (_d.services.turn().isTurnBusy && !_d.services.send().gates.skipAsked && DateTime.now().isBefore(deadline)) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    await _store.saveChain;
  }
}
