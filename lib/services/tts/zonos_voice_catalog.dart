// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/file_publication_lock.dart';
import '../tts_voice_info.dart';
import 'zonos_reference.dart';

export 'zonos_reference.dart';

final _referenceId = RegExp(r'^zonos-ref-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
final _stagedReference = RegExp(r'^\.voice-[A-Za-z0-9]+$');
const _discardedPrefix = '.discarded-';
const _embeddingSize = 192 * 4;
const _metadataMaxBytes = 4096;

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

class ZonosVoiceCatalog {
  ZonosVoiceCatalog(
    Directory models, {
    this.isReferenced,
    this.isCommitted,
    this.renamePreparedMetadata,
    this.reserveActivation,
    this.releaseActivation,
    this.currentActivation,
  }) : directory = Directory(p.join(models.path, 'zonos3-voices-v1'));

  final Directory directory;
  final Future<bool> Function(String id)? isReferenced;
  final Future<bool> Function(String id)? isCommitted;
  final Future<void> Function(File source, String path)? renamePreparedMetadata;
  final Future<void> Function(String target, String operation, DateTime expiry)? reserveActivation;
  final Future<void> Function(String operation)? releaseActivation;
  final Future<String?> Function(String target)? currentActivation;
  static const _pendingMetadata = 'metadata.pending.json';
  static const _activationMetadata = 'metadata.activation.json';
  static const maxVoices = 64;
  final _reservations = <String, _Reservation>{};

  Future<List<TtsVoiceInfo>> list() async => (await _entries()).map((entry) => entry.voice).toList();

  Future<List<({TtsVoiceInfo voice, String digest})>> _entries() async {
    if (!await directory.exists()) return const [];
    final voices = <({TtsVoiceInfo voice, String digest})>[];
    await for (final child in directory.list(followLinks: false)) {
      final id = p.basename(child.path);
      if (child is! Directory || !_referenceId.hasMatch(id)) continue;
      final embedding = File(p.join(child.path, 'embedding.bin'));
      final reference = File(p.join(child.path, 'reference.wav'));
      try {
        if (!await embedding.exists() || await embedding.length() != _embeddingSize || !await reference.exists()) {
          continue;
        }
        final metadata = await _readMetadata(child, id);
        if (metadata is Map && metadata['name'] is String && metadata['digest'] is String) {
          voices.add((voice: _voice(id, metadata['name'] as String), digest: metadata['digest'] as String));
        }
      } on FileSystemException {
        // A manually removed voice is unavailable on this host.
      } on FormatException {
        // Corrupt catalog metadata goes unused.
      }
    }
    voices.sort((a, b) => a.voice.name.compareTo(b.voice.name));
    return voices;
  }

  Future<Object?> _readMetadata(Directory entry, String id) async {
    final canonical = File(p.join(entry.path, 'metadata.json'));
    final pending = File(p.join(entry.path, _pendingMetadata));
    if (await pending.exists() && await isCommitted?.call(id) == true) {
      try {
        return await _decodeMetadata(pending);
      } on PathNotFoundException {
        // The writer can rename between checking its receipt and opening
        // the pending file. Both names refer to the same committed metadata.
      }
    }
    try {
      final metadata = await _decodeMetadata(canonical);
      if (metadata is Map && metadata['requiresReceipt'] == true && await isCommitted?.call(id) != true) return null;
      return metadata;
    } on PathNotFoundException {
      return null;
    }
  }

  Future<Object?> _decodeMetadata(File file) async {
    final handle = await file.open();
    try {
      final bytes = await handle.read(_metadataMaxBytes + 1);
      return bytes.length > _metadataMaxBytes ? null : jsonDecode(utf8.decode(bytes));
    } finally {
      await handle.close();
    }
  }

  Future<TtsVoiceInfo?> _findExisting(String digest, {String? operation}) async {
    final voices = await _entries();
    for (final existing in voices) {
      if (existing.digest == digest) return existing.voice;
    }
    final pending = _reservations.values.where((entry) => entry.expiry.isAfter(DateTime.now()));
    if (pending.any((entry) => entry.digest == digest && entry.operation != operation)) {
      throw StateError('Another Save is awaiting activation for this voice.');
    }
    if (voices.length + pending.where((entry) => entry.operation != operation).length >= maxVoices) {
      throw const FormatException('The ZONOS3 voice catalog is full');
    }
    return null;
  }

  Future<T> _serialize<T>(Future<T> Function() action) async {
    await directory.create(recursive: true);
    return withFilePublicationLock(File(p.join(directory.path, '.publication.lock')), action);
  }

  Future<void> recoverPrepared() async {
    if (await directory.exists()) await _serialize(_reconcile);
  }

  Future<void> _activate(File marker, String id) async {
    try {
      await marker.rename(p.join(marker.parent.path, 'metadata.json'));
    } on FileSystemException catch (error) {
      if (await isCommitted?.call(id) != true) rethrow;
      // SQLite already committed the assignment and both assets exist. Older
      // clients can use the canonical metadata once permission is repaired.
      print('[ZONOS3] Committed voice metadata could not be renamed: $error');
    }
  }

  Future<Uint8List?> committedEmbedding(String id) async {
    if (!_referenceId.hasMatch(id)) return null;
    final dir = p.join(directory.path, id);
    if (!await File(p.join(dir, _pendingMetadata)).exists() || await isCommitted?.call(id) != true) return null;
    final file = await File(p.join(dir, 'embedding.bin')).open();
    try {
      final bytes = await file.read(_embeddingSize + 1);
      if (bytes.length != _embeddingSize) throw const FormatException('The saved voice embedding is invalid.');
      return bytes;
    } finally {
      await file.close();
    }
  }

  Future<void> _reconcile() async {
    final referenced = isReferenced;
    _reservations.removeWhere((_, entry) => !entry.expiry.isAfter(DateTime.now()));
    final reservations = <String, _Reservation>{};
    await for (final item in directory.list(followLinks: false)) {
      if (item is! Directory) continue;
      final id = p.basename(item.path);
      if (id.startsWith(_discardedPrefix) && _referenceId.hasMatch(id.substring(_discardedPrefix.length))) {
        final marker = File(p.join(item.path, _pendingMetadata));
        final metadata = await marker.exists() ? await _reservationMetadata(marker) : null;
        final operation = metadata?['operation'];
        await _finishDiscard(item, operation is String ? operation : null);
        continue;
      }
      if (_stagedReference.hasMatch(id)) {
        // The catalog lock excludes the writer. A directory left before the
        // final rename has no ID that could have been committed to a card.
        await item.delete(recursive: true);
        continue;
      }
      if (referenced == null || !_referenceId.hasMatch(id)) continue;
      final marker = File(p.join(item.path, _pendingMetadata));
      if (!await marker.exists()) continue;
      if (await referenced(id)) {
        if (await File(p.join(item.path, 'metadata.json')).exists()) {
          await _removePublicationGuard(marker);
        } else {
          await _activate(marker, id);
        }
      } else {
        final metadata = await _reservationMetadata(marker);
        final reservation = _reservations[id] ?? await _interruptedActivation(item, metadata);
        if (reservation == null || !await _ownsFence(reservation)) {
          final operation = metadata?['operation'];
          await _discardEntry(item, operation is String ? operation : null);
        } else {
          reservations[id] = reservation;
        }
      }
    }
    _reservations
      ..clear()
      ..addAll(reservations);
  }

  Future<Map<dynamic, dynamic>?> _reservationMetadata(File marker) async {
    try {
      final metadata = await _decodeMetadata(marker);
      return metadata is Map ? metadata : null;
    } on FormatException {
      return null;
    }
  }

  Future<_Reservation?> _interruptedActivation(Directory entry, Map<dynamic, dynamic>? metadata) async {
    if (metadata == null ||
        metadata['operation'] is! String ||
        metadata['name'] is! String ||
        metadata['digest'] is! String ||
        metadata['reservationUntil'] is! int) {
      return null;
    }
    final resume = switch (metadata['resume']) {
      {'owner': final String owner, 'draft': final String draft, 'take': final String take} => (owner: owner, draft: draft, take: take),
      _ => null,
    };
    // The manifest precedes the activation write. A recoverable Save still
    // owns its reservation if the filesystem refused to create the scratch file.
    if (resume == null && !await File(p.join(entry.path, _activationMetadata)).exists()) return null;
    final until = metadata['reservationUntil'] as int;
    final now = DateTime.now();
    if (until <= now.millisecondsSinceEpoch || until > now.add(const Duration(minutes: 30)).millisecondsSinceEpoch) return null;
    final operation = metadata['operation'] as String;
    final scope = metadata['scope'];
    final target = metadata['target'];
    final embeddingDigest = metadata['embeddingDigest'];
    return (
      operation: operation,
      scope: scope is String ? scope : operation,
      name: metadata['name'] as String,
      digest: metadata['digest'] as String,
      embeddingDigest: embeddingDigest is String ? embeddingDigest : null,
      target: target is String ? target : null,
      expiry: DateTime.fromMillisecondsSinceEpoch(until),
      resume: resume,
    );
  }

  Future<bool> _ownsFence(_Reservation reservation) async {
    final read = currentActivation;
    final target = reservation.target;
    return target == null || read == null || await read(target) == reservation.operation;
  }

  Future<void> _discardEntry(Directory entry, String? operation) async {
    // Atomically hide the take under the publication lock before unlocking the
    // card. A late Save can never resume the hidden directory.
    final discarded = await entry.rename(p.join(directory.path, '$_discardedPrefix${p.basename(entry.path)}'));
    await _finishDiscard(discarded, operation);
  }

  Future<void> _finishDiscard(Directory discarded, String? operation) async {
    if (operation != null) await releaseActivation?.call(operation);
    try {
      await discarded.delete(recursive: true);
    } on FileSystemException catch (error) {
      // The discard already took effect. Leave hidden files for a later pass.
      print('[ZONOS3] Discarded voice cleanup deferred: $error');
    }
  }

  Future<void> _checkPreparedAssets(Directory entry, _Reservation reservation) async {
    final reference = await _readAsset(File(p.join(entry.path, 'reference.wav')), zonosReferenceMaxBytes);
    final embedding = await _readAsset(File(p.join(entry.path, 'embedding.bin')), _embeddingSize);
    final embeddingDigest = reservation.embeddingDigest;
    if (reference.length > zonosReferenceMaxBytes ||
        sha256.convert(reference).toString() != reservation.digest ||
        embedding.length != _embeddingSize ||
        (embeddingDigest != null && sha256.convert(embedding).toString() != embeddingDigest)) {
      throw StateError('The pending voice files are invalid. Clear the take and generate a new voice.');
    }
  }

  Future<Uint8List> _readAsset(File file, int maximumBytes) async {
    final handle = await file.open();
    try {
      return await handle.read(maximumBytes + 1);
    } finally {
      await handle.close();
    }
  }

  Future<void> abandonPrepared(String scope) async {
    if (!await directory.exists()) return;
    await _serialize(() async {
      await _reconcile();
      final abandoned = _reservations.entries.where((entry) => entry.value.scope == scope).toList();
      for (final entry in abandoned) {
        await _discardEntry(Directory(p.join(directory.path, entry.key)), entry.value.operation);
        _reservations.remove(entry.key);
      }
    });
  }

  Future<void> _removePublicationGuard(File marker) async {
    try {
      await marker.delete();
    } on FileSystemException catch (error) {
      // The canonical metadata and the database receipt are already durable.
      // The app can use the verified embedding while the native guard stays.
      print('[ZONOS3] Could not remove the committed voice publication guard: $error');
    }
  }

  Future<TtsVoiceInfo?> import({
    required String name,
    required ZonosReference reference,
    required bool Function() owned,
    required Future<Uint8List?> Function(Float32List samples, int rate) prepare,
  }) async {
    validateVoiceName(name);
    final existing = await _findExisting(sha256.convert(reference.wave.buffer.asUint8List()).toString());
    if (!owned()) return null;
    if (existing != null) return existing;
    final embedding = await prepare(reference.samples, reference.rate);
    if (embedding == null || !owned()) return null;
    return publishPrepared(name: name, reference: reference, embedding: embedding, owned: owned);
  }

  static String validateVoiceName(String name) {
    name = name.trim();
    if (name.isEmpty || name.runes.length > 80 || name.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw const FormatException('Use a voice name between 1 and 80 characters');
    }
    return name;
  }

  Future<TtsVoiceInfo?> publishPrepared({
    required String name,
    required ZonosReference reference,
    required Uint8List embedding,
    required bool Function() owned,
    String? operation,
    String? scope,
    String? target,
    VoiceDraftResume? resume,
    Future<bool> Function(TtsVoiceInfo voice)? save,
    Map<String, Object?> provenance = const {},
  }) async {
    name = validateVoiceName(name);
    final bytes = reference.wave.buffer.asUint8List();
    final digest = sha256.convert(bytes).toString();
    if (!owned()) return null;
    if (embedding.length != _embeddingSize) throw StateError('The native voice preparation returned an invalid embedding');
    if (save != null && (operation == null || isCommitted == null || isReferenced == null || (target != null && reserveActivation == null))) {
      throw ArgumentError('A character voice publication requires an operation and durable receipt checks.');
    }
    return _serialize(() async {
      await _reconcile();
      final existing = await _findExisting(digest, operation: operation);
      if (!owned()) return null;
      if (existing != null) {
        if (save == null) return existing;
        if (target != null) await reserveActivation!.call(target, operation!, DateTime.now().add(const Duration(minutes: 30)));
        try {
          return owned() && await save(existing) ? existing : null;
        } finally {
          if (target != null) await releaseActivation?.call(operation!);
        }
      }
      for (final entry in _reservations.entries) {
        if (entry.value.operation == operation && entry.value.target == target && entry.value.digest == digest) {
          return _publishCardVoice(entry.key, entry.value, save!, owned);
        }
      }
      final id = 'zonos-ref-${const Uuid().v4()}';
      final expiry = DateTime.now().add(const Duration(minutes: 30));
      final embeddingDigest = save == null ? null : sha256.convert(embedding).toString();
      final metadata = utf8.encode(
        jsonEncode({
          'name': name,
          'digest': digest,
          ...provenance,
          if (save != null) ...{
            'requiresReceipt': true,
            'embeddingDigest': embeddingDigest,
            'operation': operation,
            'scope': scope ?? operation,
            'target': ?target,
            if (resume != null) 'resume': {'owner': resume.owner, 'draft': resume.draft, 'take': resume.take},
            'reservationUntil': expiry.millisecondsSinceEpoch,
          },
        }),
      );
      if (metadata.length > _metadataMaxBytes) throw const FormatException('The voice metadata exceeds the catalog size limit.');
      final stage = await directory.createTemp('.voice-');
      try {
        await Future.wait([
          File(p.join(stage.path, 'reference.wav')).writeAsBytes(bytes, flush: true),
          File(p.join(stage.path, 'embedding.bin')).writeAsBytes(embedding, flush: true),
          File(p.join(stage.path, save == null ? 'metadata.json' : _pendingMetadata)).writeAsBytes(metadata, flush: true),
        ]);
        if (!owned()) return null;
        await stage.rename(p.join(directory.path, id));
        if (save == null) return _voice(id, name);
        final reservation = (
          operation: operation!,
          scope: scope ?? operation,
          name: name,
          digest: digest,
          embeddingDigest: embeddingDigest,
          target: target,
          expiry: expiry,
          resume: resume,
        );
        _reservations[id] = reservation;
        return await _publishCardVoice(id, reservation, save, owned);
      } finally {
        if (await stage.exists()) await stage.delete(recursive: true);
      }
    });
  }

  Future<({String draft, String take, String name})?> pendingFor(String owner, String target, String operation) async {
    if (!await directory.exists()) return null;
    return _serialize(() async {
      await _reconcile();
      for (final entry in _reservations.values) {
        final resume = entry.resume;
        if (resume != null && resume.owner == owner && entry.target == target && entry.operation == operation) {
          return (draft: resume.draft, take: resume.take, name: entry.name);
        }
      }
      return null;
    });
  }

  Future<TtsVoiceInfo?> retryPrepared(String operation, String? writerTarget, Future<bool> Function(TtsVoiceInfo) save, bool Function() owned) async {
    if (!await directory.exists()) return null;
    return _serialize(() async {
      await _reconcile();
      for (final entry in _reservations.entries) {
        if (entry.value.operation == operation && entry.value.target == writerTarget) {
          return _publishCardVoice(entry.key, entry.value, save, owned);
        }
      }
      return null;
    });
  }

  Future<TtsVoiceInfo?> _publishCardVoice(String id, _Reservation reservation, Future<bool> Function(TtsVoiceInfo) save, bool Function() owned) async {
    if (!owned()) return null;
    final target = Directory(p.join(directory.path, id));
    final marker = File(p.join(target.path, _pendingMetadata));
    final prepared = File(p.join(target.path, _activationMetadata));
    final canonical = p.join(target.path, 'metadata.json');
    try {
      if (reservation.target case final editor?) {
        await reserveActivation?.call(editor, reservation.operation, reservation.expiry);
      }
    } catch (_) {
      _reservations.remove(id);
      await _discardEntry(target, reservation.operation);
      rethrow;
    }
    try {
      await _checkPreparedAssets(target, reservation);
      await prepared.writeAsBytes(await marker.readAsBytes(), flush: true);
      final rename = renamePreparedMetadata;
      if (rename == null) {
        await prepared.rename(canonical);
      } else {
        await rename(prepared, canonical);
      }
    } on FileSystemException catch (error) {
      print('[ZONOS3] Voice metadata activation will be retried: $error');
      throw VoiceActivationPending();
    }

    // The file rename must succeed before the writer can expose the voice.
    // Until its transaction commits, Dart uses the receipt and the raw
    // renderer uses the pending marker to keep the new assets private.
    if (!owned()) return null;
    _reservations.remove(id);
    try {
      final voice = _voice(id, reservation.name);
      return await save(voice) ? voice : null;
    } finally {
      if (await isCommitted?.call(id) == true) {
        await _removePublicationGuard(marker);
      } else {
        await _discardEntry(target, reservation.operation);
      }
    }
  }

  static TtsVoiceInfo _voice(String id, String name) => TtsVoiceInfo(id: id, name: name, gender: '', language: '', engine: 'zonos3');
}
