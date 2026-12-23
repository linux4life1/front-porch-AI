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
// Hugging Face LFS SHA256 sidecars and a fast GGUF header fingerprint.
// Never walks a full multi-GB weight file.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/utils/gguf_reader.dart';

const String kModelShaSidecarSuffix = '.fpai-sha256';

const int kGgufFingerprintPrefixBytes = 16 * 1024 * 1024;

const int kModelShaSidecarMaxBytes = 128;

enum ModelHashKind { sha256, headerFingerprint }

class ModelHash {
  const ModelHash({required this.kind, required this.value});

  final ModelHashKind kind;
  final String value;

  String get label =>
      kind == ModelHashKind.sha256 ? 'SHA256' : 'Header Fingerprint';
}

String modelShaSidecarPath(String modelPath) =>
    '$modelPath$kModelShaSidecarSuffix';

bool looksLikeSha256(String? value) {
  if (value == null) return false;
  return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value.trim());
}

Future<bool> _isRegularFile(String path) async {
  try {
    return (await File(path).stat()).type == FileSystemEntityType.file;
  } catch (e) {
    debugPrint('[ModelIdentity] stat failed for ${p.basename(path)}: $e');
    return false;
  }
}

Future<void> deleteModelShaSidecar(String modelPath) async {
  try {
    final file = File(modelShaSidecarPath(modelPath));
    if (await file.exists()) await file.delete();
  } catch (e) {
    debugPrint(
      '[ModelIdentity] could not delete SHA256 sidecar for ${p.basename(modelPath)}: $e',
    );
  }
}

Future<void> saveHuggingFaceSha256(String modelPath, String sha256Hex) async {
  final hex = sha256Hex.trim().toLowerCase();
  if (!looksLikeSha256(hex)) return;
  try {
    if (!await _isRegularFile(modelPath)) return;
    final stat = await File(modelPath).stat();
    await File(modelShaSidecarPath(modelPath)).writeAsString(
      '$hex\n${stat.size}\n${stat.modified.millisecondsSinceEpoch}\n',
    );
  } catch (e) {
    debugPrint(
      '[ModelIdentity] could not save Hugging Face SHA256 for ${p.basename(modelPath)}: $e',
    );
  }
}

Future<String?> readHuggingFaceSha256(String modelPath) async {
  try {
    if (!await _isRegularFile(modelPath)) return null;
    final sidecarPath = modelShaSidecarPath(modelPath);
    if (!await _isRegularFile(sidecarPath)) return null;
    final sidecar = File(sidecarPath);
    final sidecarStat = await sidecar.stat();
    if (sidecarStat.size <= 0 || sidecarStat.size > kModelShaSidecarMaxBytes) {
      return null;
    }
    final raf = await sidecar.open(mode: FileMode.read);
    late final List<int> bytes;
    try {
      bytes = await raf.read(kModelShaSidecarMaxBytes);
    } finally {
      await raf.close();
    }
    final lines = utf8
        .decode(bytes, allowMalformed: true)
        .trim()
        .split(RegExp(r'\r?\n'));
    if (lines.length < 3) return null;
    final hex = lines[0].trim().toLowerCase();
    final size = int.tryParse(lines[1].trim());
    final mtimeMs = int.tryParse(lines[2].trim());
    if (!looksLikeSha256(hex) || size == null || mtimeMs == null) return null;
    final modelStat = await File(modelPath).stat();
    if (modelStat.size != size ||
        modelStat.modified.millisecondsSinceEpoch != mtimeMs) {
      return null;
    }
    return hex;
  } catch (e) {
    debugPrint(
      '[ModelIdentity] could not read Hugging Face SHA256 for ${p.basename(modelPath)}: $e',
    );
    return null;
  }
}

class _FingerprintCacheEntry {
  const _FingerprintCacheEntry({
    required this.size,
    required this.mtimeMs,
    required this.fingerprint,
  });

  final int size;
  final int mtimeMs;
  final String fingerprint;
}

final Map<String, _FingerprintCacheEntry> _fingerprintCache = {};

@visibleForTesting
void clearModelFingerprintCache() => _fingerprintCache.clear();

Future<String?> fingerprintGgufHeader(String modelPath) async {
  try {
    final file = File(modelPath);
    if (!await _isRegularFile(modelPath)) return null;
    final stat = await file.stat();
    final size = stat.size;
    final mtimeMs = stat.modified.millisecondsSinceEpoch;
    final cached = _fingerprintCache[modelPath];
    if (cached != null && cached.size == size && cached.mtimeMs == mtimeMs) {
      return cached.fingerprint;
    }

    final raf = await file.open(mode: FileMode.read);
    late final Uint8List prefix;
    try {
      final toRead = size < kGgufFingerprintPrefixBytes
          ? size
          : kGgufFingerprintPrefixBytes;
      prefix = await raf.read(toRead);
    } finally {
      await raf.close();
    }
    if (prefix.length < 4) return null;
    final magic = utf8.decode(prefix.sublist(0, 4), allowMalformed: true);
    if (magic != 'GGUF') return null;

    var headerBytes = prefix;
    final parsed = GGUFFileReader.parseHeaderBytes(prefix);
    if (parsed != null &&
        parsed.dataStart > 0 &&
        parsed.dataStart <= prefix.length) {
      headerBytes = Uint8List.sublistView(prefix, 0, parsed.dataStart);
    }

    final sizeBytes = ByteData(8)..setUint64(0, size, Endian.little);
    final digest = sha256.convert([
      ...headerBytes,
      ...sizeBytes.buffer.asUint8List(),
    ]).toString();
    _fingerprintCache[modelPath] = _FingerprintCacheEntry(
      size: size,
      mtimeMs: mtimeMs,
      fingerprint: digest,
    );
    return digest;
  } catch (e) {
    debugPrint(
      '[ModelIdentity] GGUF header fingerprint failed for ${p.basename(modelPath)}: $e',
    );
    return null;
  }
}

/// Hugging Face SHA256 when a sidecar exists; otherwise a GGUF header
/// fingerprint. Null when neither is available (remote models, missing files).
Future<ModelHash?> resolveModelHash(String? modelPath) async {
  if (modelPath == null || modelPath.trim().isEmpty) return null;
  final path = modelPath.trim();
  final sha = await readHuggingFaceSha256(path);
  if (sha != null) return ModelHash(kind: ModelHashKind.sha256, value: sha);
  if (!await _isRegularFile(path)) return null;
  final fingerprint = await fingerprintGgufHeader(path);
  if (fingerprint == null) return null;
  return ModelHash(kind: ModelHashKind.headerFingerprint, value: fingerprint);
}
