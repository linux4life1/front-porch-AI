// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:http/http.dart' as http;

const Set<String> kCivitaiSafeExtensions = {'.safetensors', '.gguf'};

class CivitaiVersionFile {
  const CivitaiVersionFile({
    required this.name,
    required this.type,
    required this.primary,
    this.format = '',
    this.sizeBytes,
    this.sha256,
    this.downloadUri,
    this.flaggedDangerous = false,
  });

  final String name;

  final String type;
  final bool primary;

  final String format;
  final int? sizeBytes;

  final String? sha256;
  final Uri? downloadUri;

  final bool flaggedDangerous;

  bool get isSafeWeight {
    if (flaggedDangerous) return false;
    if (format.toLowerCase().contains('pickle')) return false;
    final lower = name.toLowerCase();
    return kCivitaiSafeExtensions.any(lower.endsWith);
  }
}

const int kCivitaiRatingPg = 1;
const int kCivitaiRatingPg13 = 2;
const int kCivitaiRatingR = 4;
const int kCivitaiRatingX = 8;
const int kCivitaiRatingXxx = 16;
const int kCivitaiRatingBlocked = 32;

const int kCivitaiAdultRatingMask = ~(kCivitaiRatingPg | kCivitaiRatingPg13 | kCivitaiRatingR | kCivitaiRatingX);

const int kCivitaiImageAdultMask = ~(kCivitaiRatingPg | kCivitaiRatingPg13 | kCivitaiRatingR);

class CivitaiVersion {
  const CivitaiVersion({
    required this.id,
    required this.modelType,
    required this.files,
    this.adult = false,
    this.nsfwLevel = 0,
    this.baseModel = '',
  });

  final int id;

  final String modelType;
  final bool adult;
  final int nsfwLevel;

  final String baseModel;
  final List<CivitaiVersionFile> files;

  bool get isAdultRated => adult || (nsfwLevel & kCivitaiAdultRatingMask) != 0;
}

Uri civitaiVersionUri(int versionId, {required bool adult}) {
  return Uri.https(adult ? 'civitai.red' : 'civitai.com', '/api/v1/model-versions/$versionId');
}

CivitaiVersion? parseCivitaiVersion(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final id = decoded['id'];
  final model = decoded['model'];
  final files = decoded['files'];
  if (id is! num || model is! Map || files is! List) return null;
  final out = <CivitaiVersionFile>[];
  for (final item in files) {
    if (item is! Map) continue;
    final name = item['name']?.toString() ?? '';
    if (name.isEmpty) continue;
    out.add(_parseFile(item, name));
  }
  return CivitaiVersion(
    id: id.toInt(),
    modelType: model['type']?.toString() ?? '',
    adult: model['nsfw'] == true,
    nsfwLevel: decoded['nsfwLevel'] is num ? (decoded['nsfwLevel'] as num).toInt() : 0,
    baseModel: decoded['baseModel']?.toString().trim() ?? '',
    files: out,
  );
}

CivitaiVersionFile _parseFile(Map item, String name) {
  final meta = item['metadata'];
  final hashes = item['hashes'];
  final kb = item['sizeKB'];
  final sha = hashes is Map ? hashes['SHA256']?.toString().trim() : null;
  final url = item['downloadUrl']?.toString();
  return CivitaiVersionFile(
    name: name,
    type: item['type']?.toString() ?? '',
    primary: item['primary'] == true,
    format: meta is Map ? (meta['format']?.toString() ?? '') : '',
    sizeBytes: kb is num ? (kb * 1024).round() : null,
    sha256: sha == null || sha.isEmpty ? null : sha.toLowerCase(),
    downloadUri: url == null ? null : Uri.tryParse(url),
    flaggedDangerous: item['pickleScanResult'] == 'Danger' || item['virusScanResult'] == 'Danger',
  );
}

CivitaiVersionFile? civitaiVersionFile(CivitaiVersion version, String name) {
  for (final file in version.files) {
    if (file.name == name) return file;
  }
  return null;
}

CivitaiVersionFile? civitaiPickVersionFile(CivitaiVersion version) {
  CivitaiVersionFile? best;
  var bestScore = -1;
  for (final file in version.files) {
    if (!file.isSafeWeight) continue;
    var score = 0;
    if (file.primary) score += 8;
    final type = file.type.toLowerCase();
    if (type == 'model' || type == 'pruned model') score += 4;
    final size = file.sizeBytes ?? 0;
    final bestSize = best?.sizeBytes ?? 0;
    if (score > bestScore || (score == bestScore && size > bestSize)) {
      best = file;
      bestScore = score;
    }
  }
  return best;
}

Uri? civitaiFileDownloadUri(CivitaiVersionFile file, {required int versionId, required bool adult}) {
  final host = adult ? 'civitai.red' : 'civitai.com';
  final own = file.downloadUri;
  if (own != null &&
      own.scheme == 'https' &&
      own.host == host &&
      !own.hasPort &&
      own.userInfo.isEmpty &&
      own.path == '/api/download/models/$versionId') {
    return own;
  }
  return file.primary ? Uri.https(host, '/api/download/models/$versionId') : null;
}

enum CivitaiLookupKind { ok, needsCredential, locked, notFound, failed }

class CivitaiVersionLookup {
  const CivitaiVersionLookup(this.kind, [this.version]);

  final CivitaiLookupKind kind;
  final CivitaiVersion? version;
}

typedef CivitaiVersionFetch =
    Future<CivitaiVersionLookup> Function({required int versionId, required bool adult, String? authorization});

Future<CivitaiVersionLookup> fetchCivitaiVersion({
  required int versionId,
  required bool adult,
  String? authorization,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final http.Response response;
  try {
    response = await http
        .get(
          civitaiVersionUri(versionId, adult: adult),
          headers: {if (authorization != null && authorization.isNotEmpty) 'Authorization': authorization},
        )
        .timeout(timeout);
  } catch (_) {
    return const CivitaiVersionLookup(CivitaiLookupKind.failed);
  }
  switch (response.statusCode) {
    case 200:
      final version = parseCivitaiVersion(response.body);
      if (version == null || version.id != versionId) {
        return const CivitaiVersionLookup(CivitaiLookupKind.failed);
      }
      return CivitaiVersionLookup(CivitaiLookupKind.ok, version);
    case 401:
      return const CivitaiVersionLookup(CivitaiLookupKind.needsCredential);
    case 403:
      return const CivitaiVersionLookup(CivitaiLookupKind.locked);
    case 404:
      return const CivitaiVersionLookup(CivitaiLookupKind.notFound);
    default:
      return const CivitaiVersionLookup(CivitaiLookupKind.failed);
  }
}
