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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/gen_presets/sampler_values.dart';

import 'settings_base.dart';

class GenPresetSettings with SettingsBase {
  final Map<String, SamplerValues> _presets = {};
  final Map<String, String> _links = {};
  String? _slot;
  bool _keptFirstTuning = false;

  Map<String, SamplerValues> get presets => Map.unmodifiable(_presets);

  Map<String, String> get links => Map.unmodifiable(_links);

  String? get slot => _slot;

  bool get keptFirstTuning => _keptFirstTuning;

  String? linkedPreset(String modelKey) {
    final name = _links[modelKey];
    return name != null && _presets.containsKey(name) ? name : null;
  }

  void load() {
    _presets.clear();
    _links.clear();
    try {
      final raw = prefs?.getString(k('gen_presets'));
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final e in decoded) {
            final name = e is Map ? e['name'] : null;
            if (name is String && name.trim().isNotEmpty) {
              _presets[name] = SamplerValues.fromJson(e['values']);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[GenPresets] unreadable gen_presets, starting empty: $e');
    }
    try {
      final raw = prefs?.getString(k('gen_preset_links'));
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key is String && value is String) _links[key] = value;
          });
        }
      }
    } catch (e) {
      debugPrint('[GenPresets] unreadable gen_preset_links, none kept: $e');
    }
    _keptFirstTuning = prefs?.getBool(k('gen_presets_kept_tuning')) ?? false;
    final slot = prefs?.getString(k('gen_preset_slot'));
    _slot = slot != null && _presets.containsKey(slot) ? slot : null;
  }

  Future<void> savePreset(String name, SamplerValues values) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _presets[clean] = values;
    await _persistPresets();
    notify();
  }

  Future<void> deletePreset(String name) async {
    if (_presets.remove(name) == null) return;
    _links.removeWhere((_, v) => v == name);
    await _persistPresets();
    await _persistLinks();
    if (_slot == name) await setSlot(null);
    notify();
  }

  Future<void> link(String modelKey, String? name) async {
    if (modelKey.isEmpty) return;
    if (name == null || !_presets.containsKey(name)) {
      if (_links.remove(modelKey) == null) return;
    } else {
      _links[modelKey] = name;
    }
    await _persistLinks();
    notify();
  }

  Future<void> setSlot(String? name) async {
    _slot = name != null && _presets.containsKey(name) ? name : null;
    await prefs?.setString(k('gen_preset_slot'), _slot ?? '');
    notify();
  }

  Future<void> markKeptFirstTuning() async {
    _keptFirstTuning = true;
    await prefs?.setBool(k('gen_presets_kept_tuning'), true);
  }

  Future<void> _persistPresets() async {
    await prefs?.setString(
      k('gen_presets'),
      jsonEncode([
        for (final e in _presets.entries) {'name': e.key, 'values': e.value.toJson()},
      ]),
    );
  }

  Future<void> _persistLinks() async {
    await prefs?.setString(k('gen_preset_links'), jsonEncode(_links));
  }
}
