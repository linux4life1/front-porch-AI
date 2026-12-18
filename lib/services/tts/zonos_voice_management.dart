// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'zonos_voice_catalog.dart';

class VoiceActivationPending extends StateError {
  VoiceActivationPending() : super('Voice activation is pending. Try Save again.');
}

typedef VoiceDraftResume = ({String owner, String draft, String take});
typedef _Reservation = ({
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
// Decorate colliding labels in every picker without writing the suffix to disk.
List<TtsVoiceInfo> _displayVoices(List<({TtsVoiceInfo voice, String digest})> entries) {
  final counts = {'savannah': 1, 'wyatt': 1};
  for (final entry in entries) {
    counts.update(entry.voice.name.trim().toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
  }
  // A user-supplied name can itself look like a disambiguated label.
  final used = counts.keys.toSet();
  return entries.map((entry) {
    final v = entry.voice;
    if (counts[v.name.trim().toLowerCase()] == 1) return v;
    final base = '${v.name} · ${v.id.substring(10, 18)}';
    var label = base;
    for (int next = 2; !used.add(label.trim().toLowerCase()); next++) {
      label = '$base ($next)';
    }
    return TtsVoiceInfo(id: v.id, name: label, originalName: v.name, gender: v.gender, language: v.language, engine: v.engine);
  }).toList();
}

extension VoiceManagement on ZonosVoiceCatalog {
  Future<void> requireInstalled(Set<String> ids) => _serialize(() async {
    final installed = (await _entries()).map((entry) => entry.voice.id).toSet();
    if (!installed.containsAll(ids)) {
      throw StateError('The selected voice is no longer on this computer. Choose a different voice or the global voice before saving.');
    }
  });

  Future<int> get occupiedSlots => _serialize(() async {
    await _reconcile();
    return (await _entries()).length + _reservations.length;
  });

  Future<Directory> _managedEntry(String id) async {
    if (!_referenceId.hasMatch(id)) throw const FormatException('Select a saved local voice.');
    await _reconcile();
    final entry = Directory(p.join(directory.path, id));
    if (_reservations.containsKey(id) || await File(p.join(entry.path, ZonosVoiceCatalog._pendingMetadata)).exists()) {
      throw StateError('Finish saving this voice before changing it.');
    }
    if (!(await _entries()).any((e) => e.voice.id == id)) throw StateError('This voice is no longer installed. Refresh the library.');
    return entry;
  }

  Future<void> renameVoice(String id, String name) => _serialize(() async {
    final entry = await _managedEntry(id);
    final label = ZonosVoiceCatalog.validateVoiceName(name);
    final metadata = File(p.join(entry.path, 'metadata.json'));
    final data = await _decodeMetadata(metadata) as Map;
    data['name'] = label;
    final bytes = utf8.encode(jsonEncode(data));
    if (bytes.length > _metadataMaxBytes) throw const FormatException('Use a shorter voice name.');
    final staging = File(p.join(entry.path, '.rename-${const Uuid().v4()}'));
    try {
      await staging.writeAsBytes(bytes, flush: true);
      await staging.rename(metadata.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  });

  Future<Uint8List> originalSample(String id) => _serialize(() async {
    final entry = await _managedEntry(id);
    final wave = File(p.join(entry.path, 'reference.wav'));
    if (await FileSystemEntity.type(wave.path, followLinks: false) != FileSystemEntityType.file || await wave.length() > 16 * 1024 * 1024) {
      throw StateError('The saved sample is unavailable.');
    }
    return wave.readAsBytes();
  });

  Future<void> deleteVoice(String id, Future<void> Function(Future<void> Function() remove) checkUsage) => _serialize(() async {
    final entry = await _managedEntry(id);
    await checkUsage(() => _discardEntry(entry, null));
  });
}
