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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/model_file_check.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'kcpps_codec.dart';
import 'kobold_measured_preset.dart';
import 'kobold_preset_read.dart';

class KoboldLaunch {
  const KoboldLaunch({required this.modelPath, this.kcppsPath, this.mmprojPath, this.note});

  final String modelPath;

  final String? kcppsPath;

  final String? mmprojPath;

  final String? note;

  bool get canLaunch => modelPath.isNotEmpty;
}

KoboldLaunch resolveKoboldLaunch(StorageService storage, {String? pickedModel, String? engineDir}) {
  final b = storage.backendSettings;
  final active = b.activeKcppsPath?.trim() ?? '';
  String? preset = active.isEmpty ? null : active;
  String? note;
  String? owned;

  if (preset != null) {
    final file = File(preset);
    if (!file.existsSync()) {
      note =
          'The preset "${p.basename(preset)}" is no longer on this '
          'computer, so the app\'s own settings were used.';
      preset = null;
    } else {
      final read = _read(file);
      final named = read is KcppsOk ? read.config.modelPath : '';
      if (read is KcppsOk && named.isNotEmpty) {
        final full = kcppsModelOf(read.raw, engineDir: engineDir ?? storage.binDir.path);
        if (File(full).existsSync()) {
          owned = full;
        } else {
          note =
              'The preset "${p.basename(preset)}" names a model that is not '
              'on this computer (${p.basename(named)}), so the model chosen '
              'here was loaded with the preset\'s settings.';
        }
      }
    }
  }

  final picked = pickedModel?.trim() ?? '';
  final model = owned ?? (picked.isNotEmpty ? picked : b.lastUsedModelPath?.trim() ?? '');
  return KoboldLaunch(
    modelPath: model,
    kcppsPath: preset,
    mmprojPath: model.isEmpty ? null : storage.presetSettings.modelMmprojMap[model],
    note: note,
  );
}

Future<String?> koboldLaunchProblem(StorageService storage, {String? pickedModel}) async {
  final launch = resolveKoboldLaunch(storage, pickedModel: pickedModel);
  if (!launch.canLaunch) return 'Please select a model.';
  return await ModelFileCheck.validate(launch.modelPath) ?? await koboldPresetProblem(launch.kcppsPath);
}

const String kKoboldNoModelWords = 'No model is chosen yet. Pick one in Settings, on the Backend tab.';

class KoboldLaunchResult {
  const KoboldLaunchResult.started([this.message]) : started = true;

  const KoboldLaunchResult.refused(String this.message) : started = false;

  final bool started;
  final String? message;

  String? get refusal => started ? null : message;
}

KcppsRead _read(File file) {
  try {
    return readKcpps(file.readAsStringSync());
  } on Object catch (e) {
    return KcppsBroken('$e');
  }
}

Future<void> selectKoboldModel(StorageService storage, String modelPath) async {
  final auto = storage.backendSettings.activeKcppsPath == null;
  await storage.backendSettings.setLastUsedModelPath(modelPath);
  final saved = storage.presetSettings.modelPresetMap[modelPath];
  final usable = saved != null && saved.isNotEmpty && File(saved).existsSync();
  if (usable && auto && await koboldIsAutoMeasured(saved)) return;
  await storage.backendSettings.setActiveKcppsPath(usable ? saved : null);
}

Future<String?> chooseKoboldPreset(StorageService storage, String? path) async {
  final b = storage.backendSettings;
  await b.setActiveKcppsPath(path);
  await recordKoboldModelInUse(storage);
  final model = b.lastUsedModelPath;
  if (model == null || model.isEmpty) return null;
  await storage.presetSettings.setModelPreset(model, path ?? '');
  return model;
}

Future<void> recordKoboldModelInUse(StorageService storage, {KoboldLaunch? launch}) async {
  final model = (launch ?? resolveKoboldLaunch(storage)).modelPath;
  final b = storage.backendSettings;
  if (model.isNotEmpty && b.lastUsedModelPath != model) {
    await b.setLastUsedModelPath(model);
  }
}
