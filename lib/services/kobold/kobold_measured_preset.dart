// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The preset the speed test saves (the maintainer's ruling, 2026-10-06): a
// real, named preset, "<model file> (measured on <card>)", that model's
// preset in the model-to-preset link, and the settings auto mode takes from
// it. Not the old hidden batch file: the user asked for it, and it shows
// wherever presets do.

import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'kcpps_codec.dart';
import 'kcpps_library.dart';
import 'kcpps_summary.dart';
import 'kobold_backend_choice.dart';
import 'kobold_context_verdict.dart';
import 'kobold_launch_config.dart';
import 'kobold_speed_plan.dart';

String koboldMeasuredPresetName(String model, String card) {
  final short = koboldCardShortName(card);
  final name =
      '${p.basenameWithoutExtension(model)} (measured on '
      '${short.isEmpty ? 'this computer' : short})';
  return name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '-');
}

KoboldKnobs koboldKnobsOf(KoboldLaunchConfig c) => KoboldKnobs(
  batch: c.batchSize,
  mmq: c.mmq ?? true,
  mmap: c.useMmap,
  mlock: c.useMlock,
  flashAttention: c.flashAttention,
);

Future<KoboldKnobs?> koboldMeasuredKnobs(
  StorageService storage, {
  required String model,
  required String card,
  required String backend,
}) async {
  if (model.isEmpty) return null;
  final library = KcppsLibrary(storage.binDir.path);
  final linked = storage.presetSettings.modelPresetMap[model] ?? '';
  for (final path in {if (linked.isNotEmpty) linked, library.pathFor(koboldMeasuredPresetName(model, card))}) {
    final read = await _readIfThere(path);
    if (read == null) continue;
    final stamp = read.config.measured;
    if (stamp == null || !stamp.auto || !stamp.isHere(card: card, backend: backend)) {
      continue;
    }
    final named = kcppsModelOf(read.raw, engineDir: storage.binDir.path);
    if (!p.equals(p.normalize(named), p.normalize(model))) continue;
    return koboldKnobsOf(read.config);
  }
  return null;
}

Future<KoboldKnobs?> koboldMeasuredForCard(
  StorageService storage, {
  required String model,
  required HardwareInfo? hardware,
  bool? unified,
}) {
  if (hardware == null) return Future.value();
  final b = storage.backendSettings;
  final gpu = koboldBackendFor(
    hardware: hardware,
    cublas: b.useCublas,
    vulkan: b.useVulkan,
    rocm: b.useRocm,
    metal: b.useMetal,
    gpuId: b.gpuId,
    unified: unified,
  );
  return koboldMeasuredKnobs(storage, model: model, card: hardware.gpuName, backend: gpu.label);
}

Future<bool> koboldIsAutoMeasured(String path) async => (await _readIfThere(path))?.config.measured?.auto ?? false;

Future<KcppsOk?> _readIfThere(String path) async {
  if (path.isEmpty || !await File(path).exists()) return null;
  final read = (await KcppsLibrary.open(path)).read;
  return read is KcppsOk ? read : null;
}

String koboldMeasuredWords(KoboldLaunchConfig c, {required String card, required String backend}) =>
    (c.measured?.isHere(card: card, backend: backend) ?? false)
    ? 'Batch ${koboldTokens(c.batchSize)}, measured on this card.'
    : 'Not measured on this card yet.';
