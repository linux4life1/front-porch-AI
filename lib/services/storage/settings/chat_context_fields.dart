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

import 'package:front_porch_ai/services/kobold/kobold_context_owner.dart';
import 'package:front_porch_ai/services/kobold/kobold_context_verdict.dart' show kKoboldContextFloor;

import 'settings_base.dart';

const String _kContextBeforePreset = 'context_size_before_preset';

mixin ChatContextFields on SettingsBase {
  int _contextSize = 16384;
  int? _contextBeforePreset;

  String get backendType;
  String? get activeKcppsPath;

  bool get presetOwnsContext => koboldPresetOwnsContext(backend: backendType, kcppsPath: activeKcppsPath);

  int get contextSize => _contextSize;

  int? get contextBeforePreset => _contextBeforePreset;

  void loadChatContext(int? presetContext) {
    _contextSize = prefs?.getInt(k('context_size')) ?? presetContext ?? _contextSize;
    _contextBeforePreset = prefs?.getInt(k(_kContextBeforePreset));
  }

  Future<void> setContextSize(int value) async {
    if (_contextBeforePreset != null && value != _contextSize) {
      await _keepOwnContext(value);
    }
    await _storeContext(value);
    notify();
  }

  Future<void> followPresetContext({required bool hadPreset, required bool hasPreset, int? presetContext}) async {
    if (hasPreset) {
      if (!hadPreset) await _keepOwnContext(_contextSize);
      if (presetContext != null) await _storeContext(presetContext);
      return;
    }
    if (!hadPreset) return;
    final own = _contextBeforePreset;
    if (own != null) {
      await _keepOwnContext(null);
      await _storeContext(own);
    } else if (_contextSize < kKoboldContextFloor) {
      await _storeContext(kKoboldContextFloor);
    }
  }

  Future<void> _storeContext(int value) async {
    _contextSize = value;
    await prefs?.setInt(k('context_size'), value);
  }

  Future<void> _keepOwnContext(int? value) async {
    _contextBeforePreset = value;
    if (value == null) {
      await prefs?.remove(k(_kContextBeforePreset));
    } else {
      await prefs?.setInt(k(_kContextBeforePreset), value);
    }
  }
}
