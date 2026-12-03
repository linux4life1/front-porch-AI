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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/utils/utils.dart';

import 'kcpps_old_names.dart';
import 'kobold_launch_config.dart';

const Set<String> _managedKeys = {
  'model_param',
  'model',
  'contextsize',
  'batchsize',
  'blasbatchsize',
  'ubatchsize',
  'threads',
  'gpulayers',
  'autofitpadding',
  'usemmap',
  'usemlock',
  'quantkv',
  'noflashattention',
  'flashattention',
  'usecuda',
  'usecublas',
  'usehipblas',
  'usevulkan',
  'noswa',
  'useswa',
  'swapadding',
  'nofastforward',
  'noshift',
  'smartcache',
  'jinja',
  'mmproj',
  'mmprojcpu',
  'moecpu',
  'autofit',
  'nommq',
  'draftmodel',
  'draftamount',
  'usemtp',
  'measured',
};

const Set<String> _cudaWords = {'normal', 'mmq', 'nommq'};

sealed class KcppsRead {
  const KcppsRead();
}

class KcppsOk extends KcppsRead {
  const KcppsOk(this.config, {this.raw = const {}});

  final KoboldLaunchConfig config;

  final Map<String, dynamic> raw;

  List<String> get unmanagedKeys => config.extras.keys.toList()..sort();
}

class KcppsBroken extends KcppsRead {
  const KcppsBroken(this.reason);
  final String reason;
}

KcppsRead readKcpps(String text) {
  try {
    return _readKcpps(text);
  } on FormatException catch (e) {
    return KcppsBroken('This preset file is not valid: ${e.message}');
  } on Object catch (e) {
    return KcppsBroken('This preset file could not be understood ($e).');
  }
}

KcppsRead _readKcpps(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map) {
    return const KcppsBroken('This preset file is not a KoboldCpp config.');
  }
  final map = decoded.cast<String, dynamic>();
  try {
    jsonEncode(map);
  } on JsonUnsupportedObjectError {
    return const KcppsBroken('This preset file has a number in it that is too large to use.');
  }
  var backend = KoboldGpuBackend.none;
  int? gpuId;
  var moreGpuIds = const <int>[];
  final cuda = map['usecuda'] ?? map['usecublas'] ?? map['usehipblas'];
  var cudaOptions = const <String>[];
  if (cuda is List) {
    backend = KoboldGpuBackend.cuda;
    gpuId = cuda.map(_asInt).whereType<int>().firstOrNull;
    cudaOptions = [
      for (final o in cuda)
        if (o is String && _asInt(o) == null && !_cudaWords.contains(o)) o,
    ];
  } else if (map['usevulkan'] is List) {
    backend = KoboldGpuBackend.vulkan;
    final ids = (map['usevulkan'] as List).map(_asInt).whereType<int>();
    gpuId = ids.firstOrNull;
    moreGpuIds = ids.skip(1).toList();
  }

  final mode = kcppsHasSwaOn(map) && map['nofastforward'] == true
      ? ContextManagementMode.slidingWindowAttention
      : ContextManagementMode.fastForwardSmartCache;

  final flashOff = map.containsKey('noflashattention')
      ? map['noflashattention'] == true
      : map.containsKey('flashattention')
      ? map['flashattention'] != true
      : false;
  final moe = _asInt(map['moecpu']) ?? 0;
  final layers = _asInt(map['gpulayers']);
  final bool? mmq = cuda is List && cuda.contains('nommq')
      ? false
      : map['nommq'] is bool
      ? !(map['nommq'] as bool)
      : cuda is List && cuda.contains('mmq')
      ? true
      : null;
  final batch = kcppsBatchOf(map);

  return KcppsOk(
    KoboldLaunchConfig(
      modelPath: kcppsModelOf(map),
      contextSize: _asInt(map['contextsize']) ?? 16384,
      batchSize: batch.physical,
      logicalBatchSize: batch.logical,
      threads: _asInt(map['threads']),
      gpuLayers: layers ?? KoboldLaunchConfig.autoLayers,
      autofitPaddingMb: _asInt(map['autofitpadding']),
      useMmap: map['usemmap'] == true,
      useMlock: map['usemlock'] == true,
      kvQuant: KvQuant.parse(map['quantkv']),
      flashAttention: !flashOff,
      backend: backend,
      gpuId: gpuId,
      moreGpuIds: moreGpuIds,
      contextMode: mode,
      smartCacheSlots: _asInt(map['smartcache']) ?? 0,
      jinja: map['jinja'] == true,
      mmprojPath: map['mmproj']?.toString() ?? '',
      mmprojOnCpu: map['mmprojcpu'] == true,
      moeExpertsOnCpu: moe > 0,
      moeCpuLayers: moe > 0 ? moe : null,
      forceFit: map['autofit'] is bool ? map['autofit'] as bool : null,
      mmq: mmq,
      draftModelPath: map['draftmodel'] is String ? map['draftmodel'] as String : '',
      draftAmount: _asInt(map['draftamount']),
      useMtp: map['usemtp'] == true,
      contextShift: map['noshift'] != true,
      cudaOptions: cudaOptions,
      measured: KoboldMeasured.fromJson(map['measured']),
      extras: {
        for (final e in map.entries)
          if (!_managedKeys.contains(e.key)) e.key: e.value,
      },
    ),
    raw: map,
  );
}

const String kSwaWithFastForwardNote =
    'Sliding window was left on together with fast forward. That '
    'pairing degrades output, so sliding window is switched off here.';

String? kcppsForcedFitNote(Map<String, dynamic> map) {
  final moe = _asInt(map['moecpu']) ?? 0;
  final layers = _asInt(map['gpulayers']);
  final overridden = moe > 0 || (layers != null && layers != KoboldLaunchConfig.autoLayers);
  return map['autofit'] == true && overridden
      ? 'This preset forces automatic fit, so KoboldCpp ignores its layer '
            'count and its MoE setting.'
      : null;
}

String kcppsModelOf(Map<String, dynamic> map, {String? engineDir}) {
  String text(Object? v) => v is String ? v.trim() : '';
  var named = text(map['model_param']);
  if (named.isEmpty) {
    final model = map['model'];
    named = model is List ? (model.isEmpty ? '' : text(model.first)) : text(model);
  }
  return kcppsPathIn(named, engineDir);
}

String kcppsPathIn(String path, String? engineDir) =>
    path.isEmpty || p.isAbsolute(path) || engineDir == null || engineDir.isEmpty
    ? path
    : p.normalize(p.join(engineDir, path));

bool kcppsHasSwaOn(Map<String, dynamic> map) =>
    map.containsKey('noswa') ? map['noswa'] == false : map['useswa'] == true;

bool kcppsLeavesSwaToKobold(Map<String, dynamic> map) => !map.containsKey('noswa') && !map.containsKey('useswa');

bool kcppsSwaLeftToKobold(Map<String, dynamic> map) => kcppsLeavesSwaToKobold(map) && map['nofastforward'] != true;

const String kSwaLeftToKoboldNote =
    'This preset does not say how to handle sliding window, and this model '
    'has it. KoboldCpp switches it on together with fast forward, a pairing '
    'that degrades output. Add "noswa": true to the preset to switch it off.';

const int kKoboldLogicalBatch = 2048;

({int physical, int? logical}) kcppsBatchOf(Map<String, dynamic> map) {
  final batch = _asInt(map['batchsize'] ?? map['blasbatchsize']) ?? 512;
  final ubatch = _asInt(map['ubatchsize']);
  if (ubatch == null || ubatch <= 0) return (physical: batch, logical: null);
  return (physical: ubatch < batch ? ubatch : batch, logical: batch);
}

Map<String, int> kcppsBatchKeys(int physical, {int? logical}) {
  if (logical == null) {
    return {'batchsize': physical, 'blasbatchsize': physical};
  }
  final l = logical < physical ? physical : logical;
  return {'batchsize': l, 'blasbatchsize': l, 'ubatchsize': physical};
}

Map<String, dynamic> kcppsMap(KoboldLaunchConfig config) {
  final map = <String, dynamic>{
    ...config.extras,
    if (config.modelPath.isNotEmpty) 'model_param': config.modelPath,
    'contextsize': config.contextSize,
    ...kcppsBatchKeys(config.batchSize, logical: config.logicalBatchSize),
    'gpulayers': config.gpuLayers,
    'autofitpadding': ?config.autofitPaddingMb,
    'usemmap': config.useMmap,
    'usemlock': config.useMlock,
    'quantkv': config.kvQuant.wire,
    'threads': ?config.threads,
    'noflashattention': !config.flashAttention,
    'jinja': config.jinja,
    if (config.mmprojPath.isNotEmpty) 'mmproj': config.mmprojPath,
    if (config.mmprojOnCpu) 'mmprojcpu': true,
    'autofit': ?config.forceFit,
    if (config.mmq != null) 'nommq': !config.mmq!,
    if (config.draftModelPath.isNotEmpty) 'draftmodel': config.draftModelPath,
    'draftamount': ?config.draftAmount,
    if (config.useMtp) 'usemtp': true,
    if (config.measured case final m?) 'measured': m.toJson(),
  };

  if (config.moeExpertsOnCpu && !config.layersAreAutomatic) {
    map['moecpu'] = config.moeCpuLayers ?? 999;
  }

  switch (config.backend) {
    case KoboldGpuBackend.cuda:
      final cuda = ['normal', if (config.gpuId != null) '${config.gpuId}', ...config.cudaOptions];
      map['usecuda'] = cuda;
      map['usecublas'] = cuda;
    case KoboldGpuBackend.vulkan:
      map['usevulkan'] = [?config.gpuId, ...config.moreGpuIds];
    case KoboldGpuBackend.none:
      break;
  }

  switch (config.contextMode) {
    case ContextManagementMode.slidingWindowAttention:
      map['noswa'] = false;
      map['swapadding'] = 0;
      map['nofastforward'] = true;
      map['noshift'] = true;
    case ContextManagementMode.fastForwardSmartCache:
      map['noswa'] = true;
      map['nofastforward'] = false;
      map['noshift'] = !config.contextShift;
      if (config.smartCacheSlots > 0) {
        map['smartcache'] = config.smartCacheSlots.clamp(1, kKoboldSmartCacheMaxSlots);
      }
  }
  return map;
}

String encodeKcpps(Map<String, dynamic> map) => const JsonEncoder.withIndent('  ').convert(map);

Map<String, dynamic> kcppsMergeEdits(
  Map<String, dynamic> raw,
  Map<String, dynamic> before,
  Map<String, dynamic> after,
) {
  const groups = <Set<String>>[
    {'usecuda', 'usecublas', 'usehipblas', 'usevulkan', 'nommq'},
    {'model', 'model_param'},
    {'flashattention', 'noflashattention'},
    {'batchsize', 'blasbatchsize', 'ubatchsize'},
    {'noswa', 'useswa', 'nofastforward', 'noshift', 'swapadding', 'smartcache'},
    {'gpulayers', 'autofit', 'autofitpadding', 'moecpu'},
  ];
  bool same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
  final changed = {
    for (final k in {...before.keys, ...after.keys})
      if (!same(before[k], after[k])) k,
  };
  final out = Map<String, dynamic>.of(raw);
  for (final g in groups) {
    if (g.any(changed.contains)) {
      for (final k in g) {
        out.remove(k);
      }
      for (final k in g) {
        if (after.containsKey(k)) out[k] = after[k];
      }
    }
  }
  for (final k in changed) {
    if (groups.any((g) => g.contains(k))) continue;
    if (after.containsKey(k)) {
      out[k] = after[k];
    } else {
      out.remove(k);
    }
  }
  if (_namesCudaCard(before) == false && _namesCudaCard(after) == true) {
    out.remove('tensor_split');
  }
  return kcppsWithCurrentNames(out);
}

bool? _namesCudaCard(Map<String, dynamic> map) {
  final cuda = map['usecuda'] ?? map['usecublas'] ?? map['usehipblas'];
  if (cuda is! List) return null;
  return cuda.any((w) => w is String && int.tryParse(w.trim()) != null);
}

int? _asInt(Object? v) => switch (v) {
  int n => n,
  num n => n.isFinite ? n.toInt() : null,
  String s => int.tryParse(s.trim()),
  _ => null,
};
