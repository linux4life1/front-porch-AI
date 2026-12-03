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

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_admin_swap.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider/lane_host_factory.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class KoboldChatReload {
  KoboldChatReload({
    required KoboldService kobold,
    required StorageService storage,
    required LaneHostFactory hosts,
    required EnsureKobold ensureKobold,
  }) : _kobold = kobold,
       _storage = storage,
       _hosts = hosts,
       _ensureKobold = ensureKobold;

  final KoboldService _kobold;
  final StorageService _storage;
  final LaneHostFactory _hosts;
  final EnsureKobold _ensureKobold;

  Future<KoboldLaunchResult?> reloadChat() async {
    if (!_kobold.isProcessRunning) return null;
    final asked = resolveKoboldLaunch(_storage);
    final model = _kobold.loadedModelPath;
    final kcpps = _kobold.loadedKcppsPath;
    final was = (
      model: model,
      kcpps: kcpps,
      asked: asked,
      staged: await readStagedKoboldConfig(koboldAdminDirFor(_storage), kStagedChatConfig),
    );
    try {
      await _hosts.koboldSwapHost(role: kKoboldChatRole, model: '', kcpps: '').restore();
      await recordKoboldModelInUse(_storage);
      return null;
    } on KoboldPresetProblem catch (e) {
      _kobold.noteReloadFailed(e.message);
      await _putChoiceBack(was);
      return _refusedKeepingEngine(e.message);
    } on KoboldSwapFailed catch (e) {
      _kobold.noteReloadFailed(e.message);
      if (!_kobold.isProcessRunning) {
        return KoboldLaunchResult.refused(e.message);
      }
      final problem = await koboldLaunchProblem(_storage);
      if (problem != null) {
        await _putChoiceBack(was);
        return _refusedKeepingEngine(problem);
      }
      await _kobold.stopKobold();
      return _ensureKobold();
    }
  }

  KoboldLaunchResult _refusedKeepingEngine(String why) => KoboldLaunchResult.refused(
    'The new model was not loaded. The previous one is still running. '
    '$why',
  );

  Future<void> _putChoiceBack(({String? model, String? kcpps, KoboldLaunch asked, String? staged}) was) async {
    final model = was.model;
    if (model == null || model.isEmpty) return;
    final runs = await koboldEngineModel(_kobold.baseUrl);
    if (!koboldModelNameMatches(runs, koboldExpectedModelName({'model_param': model}))) {
      return;
    }
    final now = resolveKoboldLaunch(_storage);
    if (now.modelPath != was.asked.modelPath || now.kcppsPath != was.asked.kcppsPath) {
      return;
    }
    final recorded = was.kcpps ?? '';
    final kcpps = recorded.isNotEmpty && await File(recorded).exists() ? recorded : '';
    final b = _storage.backendSettings;
    await b.setLastUsedModelPath(model);
    await b.setActiveKcppsPath(kcpps.isEmpty ? null : kcpps);
    await _storage.presetSettings.setModelPreset(model, kcpps);
    _kobold.noteAdminLoadedPair(modelPath: model, kcppsPath: kcpps);
    final staged = was.staged;
    final dir = koboldAdminDirFor(_storage);
    if (staged != null && dir.isNotEmpty) {
      await stageKoboldConfig(dir, kStagedChatConfig, staged);
    }
    if (staged != null) _kobold.noteResident(staged);
  }

  Future<bool> loadTrial(String name, Map<String, dynamic> config) async {
    final refused = kcppsPresetProblem(config);
    if (refused != null) throw KoboldPresetProblem(refused);
    final dir = koboldAdminDirFor(_storage);
    if (!_kobold.isProcessRunning || dir.isEmpty) return false;
    final json = encodeKcpps(config);
    final file = await stageKoboldConfig(dir, name, json);
    final staged = KoboldStagedRole(
      filename: name,
      path: file.path,
      key: json,
      modelPath: kcppsModelOf(config),
      kcppsPath: '',
      expectedModel: koboldExpectedModelName(config),
      contextSize: koboldExpectedContext(config),
    );
    try {
      await _hosts
          .koboldSwapHost(role: kKoboldTrialRole, model: staged.modelPath, kcpps: '', stage: () async => staged)
          .restore();
    } on KoboldSwapFailed catch (e) {
      debugPrint('[Presets] the trial $name did not load: $e');
      return false;
    }
    return _kobold.isResident(json);
  }
}
