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
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

const String _kNoSpeedTest = 'The speed test is not available here.';

class LocalModelCard {
  LocalModelCard(this._llm, this._storage, this._models, this._hardware);

  final LLMProvider _llm;
  final StorageService _storage;
  final ModelManager _models;
  final HardwareService? _hardware;

  ({String path, GGUFModelInfo? info, int? bytes})? _cardModel;
  Timer? _cardReload;

  Future<Map<String, dynamic>> localModel() async {
    final b = _storage.backendSettings;
    final k = _llm.koboldService;
    final model = resolveKoboldLaunch(_storage).modelPath;
    final active = b.activeKcppsPath;
    final presets = [for (final f in kcppsPresetFiles(_storage.binDir.path)) await KcppsLibrary.open(f.path)];
    Map<String, dynamic>? preset;
    if (active != null) {
      final read = (await KcppsLibrary.open(active)).read;
      final swaLeft = read is KcppsOk && kcppsSwaLeftToKobold(read.raw) && await _hasSlidingWindow(model);
      preset = {
        'path': active,
        'chatTemplate': read is KcppsOk ? kcppsChatTemplatePath(read.raw) : '',
        'chatTemplateWarning': read is KcppsOk ? await _templateWarning(read.raw, model) : null,
        'chatTemplateEditable': await canEditKoboldTemplate(_storage.binDir.path, active),
        'name': kcppsPresetName(active),
        'line': kcppsShortLine(read),
        'words': switch (read) {
          KcppsOk(:final config) => kcppsPlainWords(
            config,
            machineCards: _hardware?.hardwareInfo?.cardCount,
            swaLeftToKobold: swaLeft,
          ),
          KcppsBroken(:final reason) => 'This preset cannot be read: $reason',
        },
      };
    }
    Map<String, dynamic>? auto;
    var unreadable = false;
    if (active == null && model.isNotEmpty) {
      final read = await _cardModelFor(model);
      unreadable = read.info == null || read.bytes == null;
      final hardware = _hardware?.hardwareInfo;
      final facts = KoboldStatusFacts.of(
        storage: _storage,
        hardware: hardware,
        free: await _freeForCard(),
        info: read.info,
        bytes: read.bytes,
        measured: await koboldMeasuredForCard(_storage, model: model, hardware: hardware),
      );
      auto = facts?.toJson(b.contextSize);
    }
    return {
      'model': model,
      'modelName': model.isEmpty ? null : koboldModelName(model),
      'running': k.isRunning,
      'phase': k.phase.name,
      'statusMessage': k.modelLoadingStatus,
      'preset': preset,
      'auto': auto,
      'modelUnreadable': unreadable,
      'speedTest': ?await _speedTestCard(model),
      'presets': [
        for (final e in presets) {'path': e.path, 'name': e.name, 'line': kcppsShortLine(e.read)},
      ],
    };
  }

  Future<bool> setChatPreset(String? path) async {
    if (path != null && !kcppsPresetFiles(_storage.binDir.path).any((f) => f.path == path)) {
      return false;
    }
    final problem = await koboldPresetProblem(path);
    if (problem != null) throw KoboldPresetProblem(problem);
    _cardReload?.cancel();
    await chooseKoboldPreset(_storage, path);
    if (_llm.koboldService.isProcessRunning) {
      unawaited(
        _llm.reloadChatKobold().catchError((Object e) {
          debugPrint('[web] chat reload failed: $e');
          return null;
        }),
      );
    }
    return true;
  }

  Future<bool> setLocalContext(int context) async {
    if (context < kKoboldContextMin || context > kKoboldContextMax) {
      return false;
    }
    if (_storage.backendSettings.presetOwnsContext) return false;
    await _storage.backendSettings.setContextSize(context);
    if (_llm.koboldService.isProcessRunning) {
      _cardReload?.cancel();
      _cardReload = Timer(
        kKoboldContextReloadDelay,
        () => _llm.reloadChatKobold().catchError((Object e) {
          debugPrint('[web] chat reload failed: $e');
          return null;
        }),
      );
    }
    return true;
  }

  Future<Map<String, dynamic>?> _speedTestCard(String model) async {
    final test = _llm.koboldSpeedTest;
    if (test == null) return null;
    return {...test.toJson(model: model), 'unavailable': await test.why()};
  }

  Future<Map<String, dynamic>> speedTestAsk() async {
    final test = _llm.koboldSpeedTest;
    if (test == null) return {'ask': null, 'refused': _kNoSpeedTest};
    final a = await test.ask();
    return {'ask': a.ask, 'refused': a.refusal};
  }

  Future<String?> startSpeedTest() async {
    final test = _llm.koboldSpeedTest;
    return test == null ? _kNoSpeedTest : await test.start();
  }

  void cancelSpeedTest() => _llm.koboldSpeedTest?.cancel();

  Future<Map<String, dynamic>?> _templateWarning(Map<String, dynamic> preset, String model) async =>
      (await koboldTemplateWarning(
        engineDir: _storage.binDir.path,
        templatePath: kcppsChatTemplateFile(preset, _storage.binDir.path),
        modelPath: model,
      ))?.toJson(koboldModelName(model));

  Future<bool> _hasSlidingWindow(String model) async {
    if (model.isEmpty) return false;
    try {
      return (await _cardModelFor(model)).info?.hasSlidingWindow ?? false;
    } on Object catch (e) {
      debugPrint('[web] could not read the model header for the card: $e');
      return false;
    }
  }

  Future<({String path, GGUFModelInfo? info, int? bytes})> _cardModelFor(String model) async {
    final known = _cardModel;
    if (known != null && known.path == model) return known;
    GGUFModelInfo? info;
    int? bytes;
    try {
      info = await _models.getModelArchitectureInfo(model);
      bytes = await File(model).length();
    } on FileSystemException catch (e) {
      debugPrint('[web] local model unreadable: $e');
    }
    final read = (path: model, info: info, bytes: bytes);
    if (info != null && bytes != null) _cardModel = read;
    return read;
  }

  Future<FreeMemoryMb?> _freeForCard() async {
    final hardware = _hardware;
    final k = _llm.koboldService;
    final kept = hardware?.freeBeforeEngine ?? k.freeBeforeLaunch;
    if (kept != null || hardware == null || k.isRunning) return kept;
    final free = await hardware.readFreeMemory(gpuId: _storage.backendSettings.gpuId);
    hardware.freeBeforeEngine = free;
    return free;
  }
}
