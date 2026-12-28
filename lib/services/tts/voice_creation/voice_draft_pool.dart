// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import '../zonos_reference.dart';
import 'voice_creation_models.dart';

const _idleExpiry = Duration(minutes: 30);
const _maxDrafts = 8;

/// In-memory audio belongs to one editor until discard or durable commit.
/// Receipts and reserved takes live separately and survive session teardown.
class VoiceDraftPool {
  final _entries = <String, VoiceDraft>{};
  VoiceDraft? operator [](String id) => _entries[id];
  int get memoryBytes => _entries.values.fold(0, (sum, item) => sum + item.memoryBytes);

  VoiceDraft open(String owner, String id, {bool create = false, VoiceDraft? active, VoiceDraft? waiting}) {
    _entries.removeWhere((_, draft) => !identical(draft, active) && !identical(draft, waiting) && draft.touched.add(draft.idleExpiry).isBefore(DateTime.now()));
    final current = _entries[id];
    if (current != null && current.owner == owner) {
      current.touched = DateTime.now();
      return current;
    }
    if (current != null || !create) throw StateError('This take expired or belongs to another editor.');
    if (_entries.length >= _maxDrafts) throw StateError('Too many voice drafts are open.');
    final draft = VoiceDraft(owner);
    _entries[id] = draft;
    return draft;
  }

  void committed(String owner, String id, String take) {
    final draft = _entries[id];
    if (draft != null && draft.owner == owner && draft.takes.containsKey(take)) _entries.remove(id);
  }

  void remove(String id) => _entries.remove(id);
  void clear() => _entries.clear();
}

class VoiceDraft {
  VoiceDraft(this.owner);
  final String owner;
  final takes = <String, VoiceTake>{};
  DateTime touched = DateTime.now();
  // An auditioned take may be awaiting a long character edit, including
  // suspended browser tabs. Keep the same hard draft and byte limits.
  Duration get idleExpiry => takes.values.any((take) => take.embedding != null) ? const Duration(hours: 24) : _idleExpiry;

  int get memoryBytes => takes.values.fold(0, (sum, take) => sum + take.memoryBytes);
}

class VoiceTake {
  VoiceTake(this.provider, this.reference, this.seed);
  final VoiceDesigner provider;
  final ZonosReference reference;
  final int seed;
  Uint8List? embedding;
  int get memoryBytes => reference.wave.lengthInBytes + reference.samples.lengthInBytes + (embedding?.length ?? 0);
}
