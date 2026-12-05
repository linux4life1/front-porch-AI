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

import 'kcpps_codec.dart';
import 'kobold_chat_template.dart';
import 'kobold_app_config.dart';
import 'kobold_launch_config.dart';
import 'kobold_launch_failure.dart';
import 'kobold_preset_read.dart';

Map<String, dynamic> kcppsPresetLaunchMap(
  Map<String, dynamic> preset, {
  required String modelPath,
  required String mmprojPath,
  void Function(String note)? onNote,
  bool flashAttentionOff = false,
  String? engineDir,
}) {
  final refused = kcppsPresetProblem(preset);
  if (refused != null) throw KoboldPresetProblem(refused);
  final map = Map<String, dynamic>.of(preset);
  if (modelPath.isNotEmpty) map['model_param'] = modelPath;
  map['jinja'] = true;
  final template = kcppsChatTemplatePath(map);
  if (template.isNotEmpty) {
    map['jinjatemplate'] = kcppsPathIn(template, engineDir);
  }
  if (mmprojPath.isNotEmpty) map['mmproj'] = mmprojPath;

  if (kcppsHasSwaOn(map) && map['nofastforward'] != true) {
    map['noswa'] = true;
    onNote?.call(kSwaWithFastForwardNote);
  }
  final forcedFit = kcppsForcedFitNote(map);
  if (forcedFit != null) onNote?.call(forcedFit);

  if (flashAttentionOff && kcppsRunsFlashAttention(map)) {
    map['noflashattention'] = true;
    if (KvQuant.parse(map['quantkv']).needsFlashAttention) {
      map['quantkv'] = KvQuant.f16.wire;
    }
    onNote?.call(koboldFlashAttentionNote(backend: KoboldGpuBackend.cuda, rocm: true, rocmFailedBefore: true)!);
  }
  return map;
}
