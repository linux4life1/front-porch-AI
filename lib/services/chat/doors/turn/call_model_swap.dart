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

import 'package:front_porch_ai/services/chat/doors/turn/prompt_deps.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class CallModelSwap {
  CallModelSwap(this._d);

  final PromptDeps _d;

  String? parkedOriginal;

  StorageService get _storageService => _d.services.storage;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  bool get _callMode => _d.doors.controls().callMode;
  String? get _callEvalModelOriginal => parkedOriginal;
  set _callEvalModelOriginal(String? v) => parkedOriginal = v;

  void enter() {
    if (_callEvalModelOriginal != null) return; // already parked this turn
    if (!_callMode ||
        _storageService.sttSettings.callModelName.isEmpty ||
        _llmProvider == null ||
        _llmProvider!.isLocal) {
      return;
    }
    _callEvalModelOriginal = _llmProvider!.openRouterService.modelName;
    _llmProvider!.openRouterService.configure(modelName: _storageService.sttSettings.callModelName);
  }

  void exit() {
    final original = _callEvalModelOriginal;
    if (original == null || _llmProvider == null) return;
    _callEvalModelOriginal = null;
    _llmProvider!.openRouterService.configure(modelName: original);
  }
}
