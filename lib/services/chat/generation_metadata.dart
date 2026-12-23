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
// Per-swipe generation metadata. Stored in ChatMessage.swipeMetadata so each
// swipe keeps the model and settings that produced it. No schema bump.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/storage/settings/remote_provider.dart';
import 'package:front_porch_ai/utils/gguf_reader.dart';

const String kGenerationMeta = 'generation';

Map<String, dynamic>? generationMetaOf(ChatMessage message) {
  final raw = message.activeMetadata?[kGenerationMeta];
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

String _metaString(Map<String, dynamic> meta, String key) {
  final value = meta[key];
  return value is String ? value.trim() : '';
}

String? generationIdentityKey(Map<String, dynamic>? meta) {
  if (meta == null || meta.isEmpty) return null;
  final filename = _metaString(meta, 'model_filename');
  final name = _metaString(meta, 'model_name');
  final backend = _metaString(meta, 'backend');
  final sha = meta['sha256'];
  final fingerprint = meta['header_fingerprint'];
  final hash = sha is String
      ? sha
      : fingerprint is String
      ? fingerprint
      : '';
  final key = [backend, filename.isNotEmpty ? filename : name, hash].join('|');
  return key == '||' ? null : key;
}

Future<bool> _isRegularFile(String path) async {
  try {
    return (await File(path).stat()).type == FileSystemEntityType.file;
  } catch (e) {
    debugPrint('[GenerationMetadata] stat failed for ${p.basename(path)}: $e');
    return false;
  }
}

void _put(Map<String, dynamic> out, String key, Object? value) {
  if (value == null) return;
  if (value is String && value.trim().isEmpty) return;
  out[key] = value is String ? value.trim() : value;
}

Future<String?> _quantFromGguf(String path) async {
  try {
    final file = File(path);
    if (!await _isRegularFile(path)) return null;
    final raf = await file.open(mode: FileMode.read);
    try {
      final size = await raf.length();
      final toRead = size < kGgufFingerprintPrefixBytes
          ? size
          : kGgufFingerprintPrefixBytes;
      final header = GGUFFileReader.parseHeaderBytes(await raf.read(toRead));
      final fileType = header?.meta['general.file_type'];
      if (fileType is int) return _ggufFileTypeName(fileType);
    } finally {
      await raf.close();
    }
  } catch (e) {
    debugPrint('[GenerationMetadata] GGUF quant read failed: $e');
  }
  return null;
}

/// Keep the filename's own quant token (`Q5_K_M`, `i1-Q6_K`) instead of the
/// coarser VRAM-estimate bucket that collapses those names.
String? quantFromFilenameExact(String filename) {
  final base = filename.split(RegExp(r'[/\\]')).last;
  final match = RegExp(
    r'(?:^|[^A-Za-z0-9])((?:i\d+-)?(?:IQ\d(?:_[A-Z0-9]+)+|Q\d(?:_[A-Z0-9]+)+|Q\d_\d|BF16|FP16|FP32|F16|F32))(?:[^A-Za-z0-9]|$)',
    caseSensitive: false,
  ).firstMatch(base);
  final token = match?.group(1)?.trim();
  if (token == null || token.isEmpty) return null;
  final upper = token.toUpperCase();
  if (upper.startsWith('I') && RegExp(r'^I\d+-').hasMatch(upper)) {
    return 'i${upper.substring(1)}';
  }
  return upper;
}

String? _ggufFileTypeName(int fileType) {
  const names = <int, String>{
    0: 'F32',
    1: 'F16',
    2: 'Q4_0',
    3: 'Q4_1',
    7: 'Q8_0',
    8: 'Q5_0',
    9: 'Q5_1',
    10: 'Q2_K',
    11: 'Q3_K_S',
    12: 'Q3_K_M',
    13: 'Q3_K_L',
    14: 'Q4_K_S',
    15: 'Q4_K_M',
    16: 'Q5_K_S',
    17: 'Q5_K_M',
    18: 'Q6_K',
  };
  return names[fileType];
}

Future<String?> _ggufDisplayName(String path) async {
  try {
    final file = File(path);
    if (!await _isRegularFile(path)) return null;
    final raf = await file.open(mode: FileMode.read);
    try {
      final size = await raf.length();
      final toRead = size < kGgufFingerprintPrefixBytes
          ? size
          : kGgufFingerprintPrefixBytes;
      final header = GGUFFileReader.parseHeaderBytes(await raf.read(toRead));
      final name = header?.meta['general.name'];
      if (name is String && name.trim().isNotEmpty) return name.trim();
    } finally {
      await raf.close();
    }
  } catch (e) {
    debugPrint('[GenerationMetadata] GGUF name read failed: $e');
  }
  return null;
}

Future<({bool? swa, String? kvCache})> _localKoboldLaunchFlags({
  required StorageService storage,
  KoboldService? kobold,
}) async {
  final kcppsPath =
      kobold?.loadedKcppsPath ?? storage.backendSettings.activeKcppsPath;
  if (kcppsPath != null && kcppsPath.isNotEmpty) {
    try {
      final file = File(kcppsPath);
      if (await _isRegularFile(kcppsPath)) {
        final map = jsonDecode(await file.readAsString());
        if (map is Map<String, dynamic>) {
          final swa = kcppsHasSwaOn(map) && map['nofastforward'] == true;
          final kv = KvQuant.parse(map['quantkv']).wire;
          return (swa: swa, kvCache: kv);
        }
      }
    } catch (e) {
      debugPrint('[GenerationMetadata] kcpps launch flags unread: $e');
    }
  }
  // SWA lives on a kcpps launch preset. Without one, omit it rather than
  // inventing Off.
  return (swa: null, kvCache: storage.backendSettings.kvQuant.wire);
}

/// Capture only fields that are actually known at generation time.
Future<Map<String, dynamic>> captureGenerationMetadata({
  required StorageService storage,
  KoboldService? kobold,
  LLMProvider? llmProvider,
  ChatGenerationSettings? sessionSettings,
}) async {
  final out = <String, dynamic>{};
  final backend = storage.backendSettings;
  final local = llmProvider?.isLocal ?? backend.backendType == 'kobold';
  final settings = sessionSettings;

  if (local) {
    _put(out, 'backend', 'KoboldCpp');
    _put(out, 'backend_version', kobold?.engineVersion);
    final modelPath =
        kobold?.answeringModelPath ??
        kobold?.loadedModelPath ??
        backend.lastUsedModelPath ??
        backend.kcppsModelPath;
    if (modelPath != null && modelPath.isNotEmpty) {
      final filename = p.basename(modelPath);
      _put(out, 'model_filename', filename);
      final ggufName = await _ggufDisplayName(modelPath);
      _put(out, 'model_name', ggufName ?? filename);
      _put(
        out,
        'quantization',
        quantFromFilenameExact(filename) ?? await _quantFromGguf(modelPath),
      );
      final hash = await resolveModelHash(modelPath);
      if (hash != null) {
        if (hash.kind == ModelHashKind.sha256) {
          _put(out, 'sha256', hash.value);
        } else {
          _put(out, 'header_fingerprint', hash.value);
        }
      }
    }
    final flags = await _localKoboldLaunchFlags(
      storage: storage,
      kobold: kobold,
    );
    _put(out, 'kv_cache', flags.kvCache);
    if (flags.swa != null) out['swa'] = flags.swa;
  } else {
    final kind = resolveRemoteProviderKind(
      backendType: backend.backendType,
      url: backend.remoteApiUrl,
    );
    _put(out, 'backend', remoteProviderKindLabel(kind));
    final remoteName =
        (llmProvider?.openRouterService.modelName ?? backend.remoteModelName)
            .trim();
    _put(out, 'model_name', remoteName);
    _put(
      out,
      'model_filename',
      remoteName.contains('/') ? remoteName.split('/').last : remoteName,
    );
    _put(out, 'quantization', quantFromFilenameExact(remoteName));
  }

  final context =
      settings?.resolveContextSize(storage) ??
      backend.promptContext(backend.contextSize);
  if (context > 0) out['context_size'] = context;

  _put(out, 'preset', settings?.genPresetName);

  final sampling = <String, dynamic>{};
  if (settings != null) {
    sampling['temperature'] = settings.resolveTemperature(storage);
    sampling['min_p'] = settings.resolveMinP(storage);
    sampling['top_p'] = settings.resolveTopP(storage);
    sampling['top_k'] = settings.resolveTopK(storage);
    sampling['repeat_penalty'] = settings.resolveRepeatPenalty(storage);
    sampling['max_length'] = settings.resolveMaxLength(storage);
  } else {
    sampling['temperature'] = storage.generationSettings.temperature;
    sampling['min_p'] = storage.generationSettings.minP;
    sampling['top_p'] = storage.generationSettings.topP;
    sampling['top_k'] = storage.generationSettings.topK;
    sampling['repeat_penalty'] = storage.generationSettings.repeatPenalty;
    sampling['max_length'] = storage.generationSettings.maxLength;
  }
  if (sampling.isNotEmpty) out['sampling'] = sampling;
  return out;
}

Future<void> stampGenerationMetadata(
  ChatMessage target, {
  required StorageService storage,
  KoboldService? kobold,
  LLMProvider? llmProvider,
  ChatGenerationSettings? sessionSettings,
}) async {
  try {
    final captured = await captureGenerationMetadata(
      storage: storage,
      kobold: kobold,
      llmProvider: llmProvider,
      sessionSettings: sessionSettings,
    );
    if (captured.isEmpty) return;
    final existing = target.activeMetadata;
    if (existing != null) {
      existing[kGenerationMeta] = captured;
    } else {
      target.activeMetadata = {kGenerationMeta: captured};
    }
  } catch (e) {
    debugPrint('[GenerationMetadata] stamp failed: $e');
  }
}
