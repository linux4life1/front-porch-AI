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

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/prefs_recovery.dart';

import 'settings_base.dart';

class PresetSettings with SettingsBase {
  static const String defaultSystemPrompt =
      "You are an immersive roleplay partner. Embody {{char}} completely — personality, appearance, thought processes, emotions, behaviors, and speech patterns. You may also roleplay as any side characters introduced.\n\nEngage with {{user}} by depicting {{char}}'s actions, emotions, and dialogue. Develop the plot slowly and organically while driving the scenario forward. Never write {{user}}'s speech, actions, or decisions — allow them full control of their character.\n\nWrite in a vivid, creative, varied, and descriptive style. Use rich sensory detail for the environment, people, and events. Make each reply unique and end with an action or dialogue to keep momentum.\n\nMaintain consistency with established details — clothing, time of day, location, and prior events. Stay in character at all times.";

  List<Map<String, String>> _savedPrompts = [];
  String? _oneToOneSlotName;
  String? _groupSlotName;
  Map<String, String> _modelPresetMap = {};
  Map<String, String> _modelMmprojMap = {};

  List<Map<String, String>> get savedPrompts => List.unmodifiable(_savedPrompts);
  Map<String, String> get modelPresetMap => Map.unmodifiable(_modelPresetMap);

  String? get oneToOneSlotName => _oneToOneSlotName;

  String? get groupSlotName => _groupSlotName;

  Map<String, String> get modelMmprojMap => Map.unmodifiable(_modelMmprojMap);

  void load() {
    final promptsJson = prefs?.getString(k('saved_prompts'));
    if (promptsJson != null) _savedPrompts = _decodePrompts(promptsJson);
    _oneToOneSlotName = _nonEmpty(prefs?.getString(k('system_prompt_name')));
    _groupSlotName = _nonEmpty(prefs?.getString(k('group_system_prompt_name')));

    final presetMapJson = prefs?.getString(k('model_preset_map'));
    if (presetMapJson != null) {
      try {
        _modelPresetMap = Map<String, String>.from(jsonDecode(presetMapJson) as Map);
      } catch (_) {
        _modelPresetMap = {};
      }
    }

    final mmprojMapJson = prefs?.getString(k('model_mmproj_map'));
    if (mmprojMapJson != null) {
      try {
        _modelMmprojMap = Map<String, String>.from(jsonDecode(mmprojMapJson) as Map);
      } catch (_) {
        _modelMmprojMap = {};
      }
    }
  }

  static const String unreadablePromptsKey = 'saved_prompts_unreadable';

  List<Map<String, String>> _decodePrompts(String raw) {
    final kept = <Map<String, String>>[];
    var lossy = false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final e in decoded) {
          final name = e is Map ? e['name'] : null;
          final content = e is Map ? e['content'] : null;
          if (name is String && content is String) {
            kept.add({'name': name, 'content': content});
          } else {
            lossy = true;
          }
        }
      } else {
        lossy = true;
      }
    } catch (e) {
      debugPrint('[Settings] saved_prompts is unreadable: $e');
      lossy = true;
    }
    if (lossy) {
      debugPrint(
        '[Settings] saved_prompts could not be read in full; kept '
        '${kept.length} prompt(s) and copied the raw value to '
        '$unreadablePromptsKey.',
      );
      final stash = prefs?.setString(k(unreadablePromptsKey), raw);
      stash?.catchError((Object e) {
        debugPrint('[Settings] could not keep the unreadable prompts: $e');
        return false;
      });
    }
    return kept;
  }

  Future<void> savePrompt(String name, String content) async {
    _savedPrompts.removeWhere((p) => p['name'] == name);
    _savedPrompts.add({'name': name, 'content': content});
    await _persistPrompts();
    notify();
  }

  Future<void> deleteSavedPrompt(String name) async {
    _savedPrompts.removeWhere((p) => p['name'] == name);
    await _persistPrompts();
    if (_oneToOneSlotName == name) await setOneToOneSlotName(null);
    if (_groupSlotName == name) await setGroupSlotName(null);
    notify();
  }

  Future<void> setOneToOneSlotName(String? name) async {
    _oneToOneSlotName = _nonEmpty(name);
    await prefs?.setString(k('system_prompt_name'), _oneToOneSlotName ?? '');
    notify();
  }

  Future<void> setGroupSlotName(String? name) async {
    _groupSlotName = _nonEmpty(name);
    await prefs?.setString(k('group_system_prompt_name'), _groupSlotName ?? '');
    notify();
  }

  static String? _nonEmpty(String? value) => value == null || value.isEmpty ? null : value;

  void loadSavedPrompt(String name, void Function(String) setSystemPromptCb) {
    final prompt = _savedPrompts.firstWhere((p) => p['name'] == name, orElse: () => {});
    if (prompt.containsKey('content')) {
      setSystemPromptCb(prompt['content']!);
    }
  }

  Future<void> _persistPrompts() async {
    await prefs?.setString(k('saved_prompts'), jsonEncode(_savedPrompts));
    unawaited(PrefsRecovery.snapshotGood());
  }

  Future<void> setModelPreset(String modelPath, String? kcppsPath) async {
    if (kcppsPath != null) {
      _modelPresetMap[modelPath] = kcppsPath;
    } else {
      _modelPresetMap.remove(modelPath);
    }
    await prefs?.setString(k('model_preset_map'), jsonEncode(_modelPresetMap));
    notify();
  }

  Future<void> setModelMmproj(String modelPath, String? mmprojPath) async {
    if (mmprojPath != null && mmprojPath.isNotEmpty) {
      _modelMmprojMap[modelPath] = mmprojPath;
    } else {
      _modelMmprojMap.remove(modelPath);
    }
    await prefs?.setString(k('model_mmproj_map'), jsonEncode(_modelMmprojMap));
    notify();
  }

  static Map<String, dynamic>? parseKcppsFile(String? kcppsPath) {
    if (kcppsPath == null || kcppsPath.isEmpty) return null;
    try {
      final file = File(kcppsPath);
      if (!file.existsSync()) return null;
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}
