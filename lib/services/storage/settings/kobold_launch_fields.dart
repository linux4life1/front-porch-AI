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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/kobold/kobold_idle_unload.dart';
import 'package:front_porch_ai/services/kobold/kobold_keeper_budget.dart';
import 'package:front_porch_ai/services/kobold/kobold_launch_config.dart';
import 'package:front_porch_ai/services/kobold/kobold_mmq_timing.dart';

import 'settings_base.dart';

mixin KoboldLaunchFields on SettingsBase {
  bool _gpuLayersManual = false;
  bool _gpuLayersNoteSeen = false;
  KvQuant? _kvQuantNamed;
  bool _rocmFlashAttentionFailed = false;
  bool _gemma4VulkanFlashAttention = false;
  bool _batchAutomatic = true;
  Set<String> _keeperFailed = const {};
  int _idleUnloadMinutes = 0;
  int _keepRecentChats = 0;
  int? _engineContextSize;

  String get backendType;

  int? get engineContextSize => _engineContextSize;

  void setEngineContextSize(int? value) {
    if (value == _engineContextSize) return;
    _engineContextSize = value;
    notify();
  }

  int promptContext(int wanted) {
    final engine = _engineContextSize;
    if (backendType != 'kobold' || engine == null || engine >= wanted) {
      return wanted;
    }
    return engine;
  }

  bool _presetGateSkipped = false;
  Map<String, bool> _mmqTimed = const {};
  Map<String, Map<String, List<KoboldSpeed>>> _mmqSamples = {};

  ({String key, bool on})? _mmqTrial;

  bool get batchAutomatic => _batchAutomatic;

  Future<void> setBatchAutomatic(bool value) async {
    _batchAutomatic = value;
    await prefs?.setBool(k('kobold_batch_automatic'), value);
    notify();
  }

  int get idleUnloadMinutes => _idleUnloadMinutes;

  Future<void> setIdleUnloadMinutes(int value) async {
    if (!kKoboldIdleUnloadChoices.contains(value)) {
      debugPrint('Idle unload of $value minutes is not a choice; ignored.');
      return;
    }
    _idleUnloadMinutes = value;
    await prefs?.setInt(k('kobold_idle_unload_minutes'), value);
    notify();
  }

  int get keepRecentChats => _keepRecentChats;

  Future<void> setKeepRecentChats(int value) async {
    if (!kKoboldKeepRecentChoices.contains(value)) {
      debugPrint('Keeping $value recent chats is not a choice; ignored.');
      return;
    }
    _keepRecentChats = value;
    await prefs?.setInt(k('kobold_keep_recent_chats'), value);
    notify();
  }

  bool keeperFailedFor(String? engineVersion, String model) => _keeperFailed.contains(_keeperKey(engineVersion, model));

  Future<void> noteKeeperFailed(String? engineVersion, String model) async {
    final key = _keeperKey(engineVersion, model);
    if (_keeperFailed.contains(key)) return;
    _keeperFailed = {..._keeperFailed, key};
    await prefs?.setStringList(k('kobold_keeper_failed'), _keeperFailed.toList());
    notify();
  }

  static String _keeperKey(String? version, String model) => '${version ?? ''}|${model.trim()}';

  bool get presetGateSkipped => _presetGateSkipped;

  Future<void> setPresetGateSkipped(bool value) async {
    _presetGateSkipped = value;
    await prefs?.setBool(k('kobold_preset_gate_skipped'), value);
    notify();
  }

  bool? mmqFor(String card, String? engineVersion) => _mmqTimed[_mmqKey(card, engineVersion)];

  Future<void> setMmqFor(String card, String? engineVersion, bool on) async {
    _mmqTimed = {..._mmqTimed, _mmqKey(card, engineVersion): on};
    await prefs?.setString(k('kobold_mmq_timed'), jsonEncode(_mmqTimed));
    notify();
  }

  static String _mmqKey(String card, String? version) => '${card.trim()}|${version ?? ''}';

  bool mmqForLaunch(String card, String? engineVersion) {
    final key = _mmqKey(card, engineVersion);
    final learned = mmqFor(card, engineVersion);
    if (learned != null) {
      _mmqTrial = null;
      return learned;
    }
    final on = koboldTurnSeconds(_mmqSamples[key]?['on'] ?? const []) == null;
    _mmqTrial = (key: key, on: on);
    return on;
  }

  void pauseMmqLearning() => _mmqTrial = null;

  void noteKoboldOutput(String text) {
    final trial = _mmqTrial;
    if (trial == null) return;
    final speeds = [for (final line in text.split('\n')) ?parseKoboldSpeed(line)];
    if (speeds.isEmpty) return;
    final both = _mmqSamples[trial.key] ??= {};
    final phase = trial.on ? 'on' : 'off';
    both[phase] = koboldKeepTimed([...?both[phase], ...speeds]);
    final faster = koboldMmqFaster(on: both['on'] ?? const [], off: both['off'] ?? const []);
    if (faster != null) {
      _mmqSamples.remove(trial.key);
      _mmqTrial = null;
      _mmqTimed = {..._mmqTimed, trial.key: faster};
      unawaited(prefs?.setString(k('kobold_mmq_timed'), jsonEncode(_mmqTimed)));
    }
    unawaited(
      prefs?.setString(
        k('kobold_mmq_samples'),
        jsonEncode({
          for (final e in _mmqSamples.entries)
            e.key: {
              for (final s in e.value.entries)
                s.key: [
                  for (final r in s.value) [r.read, r.readSeconds, r.written, r.writeSeconds],
                ],
            },
        }),
      ),
    );
  }

  static Map<String, Map<String, List<KoboldSpeed>>> _readMmqSamples(String? text) {
    if (text == null) return {};
    try {
      final map = jsonDecode(text) as Map<String, dynamic>;
      return {
        for (final e in map.entries)
          e.key: {
            for (final s in (e.value as Map<String, dynamic>).entries)
              s.key: [
                for (final r in s.value as List)
                  (
                    read: (r as List)[0] as int,
                    readSeconds: (r[1] as num).toDouble(),
                    written: r[2] as int,
                    writeSeconds: (r[3] as num).toDouble(),
                  ),
              ],
          },
      };
    } on Object catch (e) {
      debugPrint('Unreadable MMQ samples dropped: $e');
      return {};
    }
  }

  bool get rocmFlashAttentionFailed => _rocmFlashAttentionFailed;

  Future<void> setRocmFlashAttentionFailed(bool value) async {
    _rocmFlashAttentionFailed = value;
    await prefs?.setBool(k('rocm_flash_attention_failed'), value);
    notify();
  }

  Future<void> retryRocmFlashAttention() async {
    if (_rocmFlashAttentionFailed) await setRocmFlashAttentionFailed(false);
  }

  bool get gemma4VulkanFlashAttention => _gemma4VulkanFlashAttention;

  Future<void> setGemma4VulkanFlashAttention(bool value) async {
    _gemma4VulkanFlashAttention = value;
    await prefs?.setBool(k('gemma4_vulkan_flash_attention'), value);
    notify();
  }

  bool get gpuLayersManual => _gpuLayersManual;

  bool get gpuLayersConfigured => prefs?.containsKey(k('gpu_layers')) ?? false;

  int? get retiredGpuLayers => _gpuLayersManual || _gpuLayersNoteSeen ? null : prefs?.getInt(k('gpu_layers'));

  KvQuant get kvQuant => _kvQuantNamed ?? KvQuant.parse(prefs?.getInt(k('kv_quantization_level')) ?? 0);

  void loadKoboldLaunch() {
    _gpuLayersManual = prefs?.getBool(k('gpu_layers_manual')) ?? false;
    final seen = prefs?.getBool(k('gpu_layers_note_seen'));
    if (seen == null) {
      _gpuLayersNoteSeen = !gpuLayersConfigured;
      unawaited(prefs?.setBool(k('gpu_layers_note_seen'), _gpuLayersNoteSeen));
    } else {
      _gpuLayersNoteSeen = seen;
    }
    final named = prefs?.getString(k('kv_quant'));
    _kvQuantNamed = named == null ? null : KvQuant.parse(named);
    _rocmFlashAttentionFailed = prefs?.getBool(k('rocm_flash_attention_failed')) ?? false;
    _gemma4VulkanFlashAttention = prefs?.getBool(k('gemma4_vulkan_flash_attention')) ?? false;
    _batchAutomatic =
        prefs?.getBool(k('kobold_batch_automatic')) ?? !(prefs?.containsKey(k('blas_batch_size')) ?? false);
    _presetGateSkipped = prefs?.getBool(k('kobold_preset_gate_skipped')) ?? false;
    final idle = prefs?.getInt(k('kobold_idle_unload_minutes')) ?? 0;
    _idleUnloadMinutes = kKoboldIdleUnloadChoices.contains(idle) ? idle : 0;
    final recent = prefs?.getInt(k('kobold_keep_recent_chats')) ?? 0;
    _keepRecentChats = kKoboldKeepRecentChoices.contains(recent) ? recent : 0;
    _keeperFailed = {...?prefs?.getStringList(k('kobold_keeper_failed'))};
    _mmqTimed = _readMmqTimed(prefs?.getString(k('kobold_mmq_timed')));
    _mmqSamples = _readMmqSamples(prefs?.getString(k('kobold_mmq_samples')));
  }

  static Map<String, bool> _readMmqTimed(String? text) {
    if (text == null) return const {};
    try {
      final map = jsonDecode(text);
      if (map is! Map) return const {};
      return {
        for (final e in map.entries)
          if (e.value is bool) '${e.key}': e.value as bool,
      };
    } on FormatException catch (e) {
      debugPrint('Unreadable MMQ timings dropped: $e');
      return const {};
    }
  }

  Future<void> setGpuLayersManual(bool value) async {
    _gpuLayersManual = value;
    await prefs?.setBool(k('gpu_layers_manual'), value);
    if (value && !_gpuLayersNoteSeen) return dismissGpuLayersNote();
    notify();
  }

  Future<void> dismissGpuLayersNote() async {
    _gpuLayersNoteSeen = true;
    await prefs?.setBool(k('gpu_layers_note_seen'), true);
    notify();
  }

  Future<void> setKvQuant(KvQuant value) async {
    _kvQuantNamed = value;
    await prefs?.setString(k('kv_quant'), value.wire);
    notify();
  }
}
