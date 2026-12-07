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

import 'package:front_porch_ai/services/gen_presets/gen_presets.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class GenPresetsFacade {
  GenPresetsFacade(this._storage);

  final StorageService _storage;

  GenPresetActions get _actions => GenPresetActions(_storage);
  GenPresetFollower get _follower => _storage.genPresetFollower;

  bool has(String name) => _storage.genPresets.presets.containsKey(name);

  SamplerValues? valuesOf(String name) => _storage.genPresets.presets[name];

  String get currentModelKey => _follower.model.key;

  Map<String, Object?> read() {
    final presets = _storage.genPresets;
    final model = _follower.model;
    return {
      'presets': [
        for (final e in presets.presets.entries) {'name': e.key, 'values': e.value.toJson()},
      ],
      'slot': presets.slot,
      'state': _actions.state.name,
      'model': model.isEmpty ? null : {'key': model.key, 'label': model.label, 'local': model.isLocal},
      'linked': model.isEmpty ? null : presets.linkedPreset(model.key),
      'links': presets.links,
      'recommended': _follower.recommended.value.toJson(),
      'appDefaults': SamplerValues.appDefaults.toJson(),
      'live': _actions.live.toJson(),
      'notice': _follower.notice.value?.toJson(),
    };
  }

  Future<void> save(String name, Object? values) async {
    if (values is Map) {
      await SamplerValues.fromJson(values).applyTo(_storage.generationSettings, _storage.backendSettings);
    }
    await _actions.saveAs(name);
  }

  Future<void> load(String name) => _actions.load(name);

  Future<void> delete(String name) => _actions.delete(name);

  Future<void> link(String? name, {String? modelKey}) => _actions.link(name, modelKey: modelKey);

  Future<void> resetAll() => _actions.resetAll();

  Future<bool> undo(int id) => _follower.undo(id);

  void dismiss(int id) => _follower.dismissNotice(id);
}
