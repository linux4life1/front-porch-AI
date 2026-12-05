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

import 'package:front_porch_ai/services/llm_service.dart' show LlmRequestCancel;

enum ObjectiveSkip { notRunning, skipped, tooLate }

class ObjectiveCheckSkip {
  LlmRequestCancel? _cancel;
  bool _applying = false;

  LlmRequestCancel begin() {
    _applying = false;
    return _cancel = LlmRequestCancel();
  }

  bool startApplying(LlmRequestCancel cancel) {
    if (cancel.isCancelled) return false;
    _applying = true;
    return true;
  }

  void end(LlmRequestCancel cancel) {
    if (!identical(_cancel, cancel)) return;
    _cancel = null;
    _applying = false;
  }

  ObjectiveSkip skip() {
    final cancel = _cancel;
    if (cancel == null || cancel.isCancelled) return ObjectiveSkip.notRunning;
    if (_applying) return ObjectiveSkip.tooLate;
    cancel.cancel();
    return ObjectiveSkip.skipped;
  }
}
