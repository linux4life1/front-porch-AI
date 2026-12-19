// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../tts_voice_info.dart';

class VoiceActivationPending extends StateError {
  VoiceActivationPending() : super('Voice activation is pending. Try Save again.');
}

typedef VoiceDraftResume = ({String owner, String draft, String take});
typedef VoiceReservation = ({
  String operation,
  String scope,
  String name,
  String digest,
  String? embeddingDigest,
  String? target,
  DateTime expiry,
  VoiceDraftResume? resume,
});

// Preserve legacy names and identity, including on audio deduplication.
// Decorate colliding labels in every picker without writing the prefix to disk.
List<TtsVoiceInfo> displayVoices(List<({TtsVoiceInfo voice, String digest})> entries) {
  final counts = {'savannah': 1, 'wyatt': 1};
  for (final entry in entries) {
    counts.update(entry.voice.name.trim().toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
  }
  // A user-supplied name can itself look like a disambiguated label.
  final used = counts.keys.toSet();
  return entries.map((entry) {
    final v = entry.voice;
    if (counts[v.name.trim().toLowerCase()] == 1) return v;
    final token = v.id.substring(10, 18);
    var label = '$token · ${v.name}';
    for (int next = 2; !used.add(label.trim().toLowerCase()); next++) {
      label = '$next · $token · ${v.name}';
    }
    return TtsVoiceInfo(id: v.id, name: label, originalName: v.name, gender: v.gender, language: v.language, engine: v.engine);
  }).toList();
}

/// Filesystem access for catalog listings and changes to validated entries.
/// The catalog holds the publication lock for the lifetime of each mutation.
class ZonosVoiceFiles {
  ZonosVoiceFiles(this.directory, this.isCommitted);

  final Directory directory;
  final Future<bool> Function(String id)? isCommitted;
  static final referenceId = RegExp(r'^zonos-ref-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
  static const pendingMetadata = 'metadata.pending.json';
  static const embeddingSize = 192 * 4;
  static const metadataMaxBytes = 4096;

  Future<List<({TtsVoiceInfo voice, String digest})>> entries() async {
    if (!await directory.exists()) return const [];
    final voices = <({TtsVoiceInfo voice, String digest})>[];
    await for (final child in directory.list(followLinks: false)) {
      final id = p.basename(child.path);
      if (child is! Directory || !referenceId.hasMatch(id)) continue;
      final embedding = File(p.join(child.path, 'embedding.bin'));
      final reference = File(p.join(child.path, 'reference.wav'));
      try {
        if (!await embedding.exists() || await embedding.length() != embeddingSize || !await reference.exists()) {
          continue;
        }
        final metadata = await _readMetadata(child, id);
        if (metadata is Map && metadata['name'] is String && metadata['digest'] is String) {
          voices.add((voice: voice(id, metadata['name'] as String), digest: metadata['digest'] as String));
        }
      } on FileSystemException {
        // A manually removed voice is unavailable on this host.
      } on FormatException {
        // Corrupt catalog metadata goes unused.
      }
    }
    voices.sort((a, b) {
      final order = a.voice.name.compareTo(b.voice.name);
      return order == 0 ? a.voice.id.compareTo(b.voice.id) : order;
    });
    return voices;
  }

  Future<Object?> _readMetadata(Directory entry, String id) async {
    final canonical = File(p.join(entry.path, 'metadata.json'));
    final pending = File(p.join(entry.path, pendingMetadata));
    if (await pending.exists() && await isCommitted?.call(id) == true) {
      try {
        return await decodeMetadata(pending);
      } on PathNotFoundException {
        // The writer can rename between checking its receipt and opening
        // the pending file. Both names refer to the same committed metadata.
      }
    }
    try {
      final metadata = await decodeMetadata(canonical);
      if (metadata is Map && metadata['requiresReceipt'] == true && await isCommitted?.call(id) != true) return null;
      return metadata;
    } on PathNotFoundException {
      return null;
    }
  }

  Future<Object?> decodeMetadata(File file) async {
    final handle = await file.open();
    try {
      final bytes = await handle.read(metadataMaxBytes + 1);
      return bytes.length > metadataMaxBytes ? null : jsonDecode(utf8.decode(bytes));
    } finally {
      await handle.close();
    }
  }

  Future<void> rename(Directory entry, String label) async {
    final metadata = File(p.join(entry.path, 'metadata.json'));
    final data = await decodeMetadata(metadata) as Map;
    data['name'] = label;
    final bytes = utf8.encode(jsonEncode(data));
    if (bytes.length > metadataMaxBytes) throw const FormatException('Use a shorter voice name.');
    final staging = File(p.join(entry.path, '.rename-${const Uuid().v4()}'));
    try {
      await staging.writeAsBytes(bytes, flush: true);
      await staging.rename(metadata.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }

  Future<Uint8List> originalSample(Directory entry) async {
    final wave = File(p.join(entry.path, 'reference.wav'));
    if (await FileSystemEntity.type(wave.path, followLinks: false) != FileSystemEntityType.file || await wave.length() > 16 * 1024 * 1024) {
      throw StateError('The saved sample is unavailable.');
    }
    return wave.readAsBytes();
  }

  static TtsVoiceInfo voice(String id, String name) => TtsVoiceInfo(id: id, name: name, gender: '', language: '', engine: 'zonos3');
}
