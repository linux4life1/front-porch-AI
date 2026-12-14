// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../tts_voice_info.dart';

const zonosReferenceMaxBytes = 6 * 1024 * 1024;
final _referenceId = RegExp(r'^zonos-ref-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
const _embeddingSize = 192 * 4;

typedef ZonosReference = ({Float32List samples, ByteData wave, int rate});

Future<ZonosReference> parseZonosReference(Uint8List bytes) => Isolate.run(() => readZonosReference(bytes));

ZonosReference readZonosReference(Uint8List bytes) {
  if (bytes.length < 44 || bytes.length > zonosReferenceMaxBytes) throw const FormatException('Invalid WAV file size');
  final wave = ByteData.sublistView(bytes);
  int u16(int offset) => wave.getUint16(offset, Endian.little);
  int u32(int offset) => wave.getUint32(offset, Endian.little);
  if (wave.getUint32(0) != 0x52494646 || wave.getUint32(8) != 0x57415645 || u32(4) != bytes.length - 8) {
    throw const FormatException('Choose a RIFF WAV reference');
  }

  int? format;
  int? audio;
  int? audioBytes;
  for (var at = 12; at + 8 <= bytes.length;) {
    final id = wave.getUint32(at);
    final size = u32(at + 4);
    final start = at + 8;
    at = start + size + (size.isOdd ? 1 : 0);
    if (at > bytes.length) throw const FormatException('The WAV reference has an incomplete chunk');
    if (id == 0x666d7420 && size >= 16) format ??= start;
    if (id == 0x64617461 && audio == null) {
      audio = start;
      audioBytes = size;
    }
  }
  if (format == null || audio == null || audioBytes == null) throw const FormatException('The WAV reference is missing audio data');
  final channels = u16(format + 2);
  final rate = u32(format + 4);
  final stride = channels * 2;
  if (u16(format) != 1 ||
      u16(format + 14) != 16 ||
      (channels != 1 && channels != 2) ||
      u16(format + 12) != stride ||
      rate < 8000 ||
      rate > 48000 ||
      audioBytes % stride != 0) {
    throw const FormatException('Choose a 16-bit PCM WAV at 8–48 kHz with one or two channels');
  }

  final frames = audioBytes ~/ stride;
  if (frames < rate || frames > rate * 30) throw const FormatException('Choose a recording between 1 and 30 seconds');
  final samples = Float32List(frames);
  final canonical = zonosWavHeader(frames * 2, rate, dataSize: frames * 2);
  var peak = 0;
  for (var frame = 0; frame < frames; frame++) {
    final at = audio + frame * stride;
    var sample = wave.getInt16(at, Endian.little);
    if (channels == 2) sample = (sample + wave.getInt16(at + 2, Endian.little)) ~/ 2;
    final amplitude = sample.abs();
    if (amplitude > peak) peak = amplitude;
    samples[frame] = sample / 32768;
    canonical.setInt16(44 + frame * 2, sample, Endian.little);
  }
  if (peak < 256) throw const FormatException('The WAV reference is too quiet');
  return (samples: samples, wave: canonical, rate: rate);
}

ByteData zonosWavHeader(int bytes, int rate, {int dataSize = 0}) => ByteData(44 + dataSize)
  ..setUint32(0, 0x52494646)
  ..setUint32(4, bytes + 36, Endian.little)
  ..setUint32(8, 0x57415645)
  ..setUint32(12, 0x666d7420)
  ..setUint32(16, 16, Endian.little)
  ..setUint16(20, 1, Endian.little)
  ..setUint16(22, 1, Endian.little)
  ..setUint32(24, rate, Endian.little)
  ..setUint32(28, rate * 2, Endian.little)
  ..setUint16(32, 2, Endian.little)
  ..setUint16(34, 16, Endian.little)
  ..setUint32(36, 0x64617461)
  ..setUint32(40, bytes, Endian.little);

class ZonosVoiceCatalog {
  ZonosVoiceCatalog(Directory models, {this.isReferenced, this.isCommitted}) : directory = Directory(p.join(models.path, 'zonos3-voices-v1'));

  final Directory directory;
  final Future<bool> Function(String id)? isReferenced;
  final Future<bool> Function(String id)? isCommitted;
  static const _pendingMetadata = 'metadata.pending.json';
  Future<void> _published = Future<void>.value();
  static const maxVoices = 64;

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
        if (!await embedding.exists() ||
            await embedding.length() != _embeddingSize ||
            !await reference.exists()) {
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
      return await _decodeMetadata(canonical);
    } on PathNotFoundException {
      return null;
    }
  }

  Future<Object?> _decodeMetadata(File file) async {
    final handle = await file.open();
    try {
      final bytes = await handle.read(1025);
      return bytes.length > 1024 ? null : jsonDecode(utf8.decode(bytes));
    } finally {
      await handle.close();
    }
  }

  Future<TtsVoiceInfo?> _findExisting(String digest) async {
    final voices = await _entries();
    for (final existing in voices) {
      if (existing.digest == digest) return existing.voice;
    }
    if (voices.length >= maxVoices) throw const FormatException('The ZONOS3 voice catalog is full');
    return null;
  }

  Future<T> _serialize<T>(Future<T> Function() action) async {
    final previous = _published;
    final publication = Completer<void>();
    _published = publication.future;
    await previous;
    try {
      await directory.create(recursive: true);
      final lock = await File(p.join(directory.path, '.publication.lock')).open(mode: FileMode.append);
      try {
        // Another app process on the same library must not reclaim a
        // reservation while its owner is still writing the card.
        await lock.lock(FileLock.blockingExclusive);
        return await action();
      } finally {
        await lock.close();
      }
    } finally {
      publication.complete();
    }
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
    if (referenced == null || !await directory.exists()) return;
    await for (final item in directory.list(followLinks: false)) {
      if (item is! Directory || !_referenceId.hasMatch(p.basename(item.path))) continue;
      final marker = File(p.join(item.path, _pendingMetadata));
      if (!await marker.exists()) continue;
      final id = p.basename(item.path);
      if (await referenced(id)) {
        await _activate(marker, id);
      } else {
        await item.delete(recursive: true);
      }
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
    Future<bool> Function(TtsVoiceInfo voice)? save,
    Map<String, Object?> provenance = const {},
  }) async {
    name = validateVoiceName(name);
    final bytes = reference.wave.buffer.asUint8List();
    final digest = sha256.convert(bytes).toString();
    if (!owned()) return null;
    if (embedding.length != _embeddingSize) throw StateError('The native voice preparation returned an invalid embedding');
    // A draft stays undiscoverable in the catalog until its card/member
    // writer succeeds. The marker lets startup recover after the card row
    // commits but before the catalog's visibility changes.
    return _serialize(() async {
      await _reconcile();
      final existing = await _findExisting(digest);
      if (!owned()) return null;
      if (existing != null) return save == null || await save(existing) ? existing : null;
      await directory.create(recursive: true);
      final id = 'zonos-ref-${const Uuid().v4()}';
      final stage = await directory.createTemp('.voice-');
      try {
        await Future.wait([
          File(p.join(stage.path, 'reference.wav')).writeAsBytes(bytes, flush: true),
          File(p.join(stage.path, 'embedding.bin')).writeAsBytes(embedding, flush: true),
          File(
            p.join(stage.path, save == null ? 'metadata.json' : _pendingMetadata),
          ).writeAsString(jsonEncode({'name': name, 'digest': digest, ...provenance}), flush: true),
        ]);
        if (!owned()) return null;
        final target = await stage.rename(p.join(directory.path, id));
        final voice = _voice(id, name);
        if (save == null) return voice;

        final marker = File(p.join(target.path, _pendingMetadata));
        var stored = false;
        try {
          stored = await save(voice);
        } finally {
          if (stored || await isReferenced?.call(id) == true) {
            await _activate(marker, voice.id);
          } else {
            await target.delete(recursive: true);
          }
        }
        return stored ? voice : null;
      } finally {
        if (await stage.exists()) await stage.delete(recursive: true);
      }
    });
  }

  static TtsVoiceInfo _voice(String id, String name) => TtsVoiceInfo(id: id, name: name, gender: '', language: '', engine: 'zonos3');
}
