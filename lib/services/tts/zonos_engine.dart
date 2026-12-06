// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../models/zonos_accent.dart';
import '../storage_service.dart';
import '../tts_engine.dart';
import '../tts_voice_info.dart';
import 'zonos_bindings.dart';
import 'zonos_model_pack.dart';

const zonosSampleRate = 44100;
const zonosEngineId = 'zonos3';
int zonosOutputRate(double speed) => (zonosSampleRate * (speed.isFinite ? speed.clamp(0.5, 2) : 1)).round();

class ZonosEngine extends TtsEngine {
  ZonosEngine(this._storage);

  final StorageService _storage;
  late final _native = ZonosBindings.load();
  late ZonosModelPack _pack = ZonosModelPack(_storage.modelsDir);
  late String _modelsPath = _storage.modelsDir.absolute.path;
  Pointer<Void> _runtime = nullptr;
  _ZonosJob? _job;
  int _epoch = 0;
  Future<void>? _releasing;

  @override
  String get engineName => 'ZONOS3 Mini';
  @override
  String get engineId => zonosEngineId;
  bool get supported => _native != null;
  bool get hasFiles => supported && ZonosModelPack(_storage.modelsDir).hasFiles;

  @override
  List<TtsVoiceInfo> get availableVoices => const [
    TtsVoiceInfo(id: 'savannah', name: 'Savannah', gender: 'Female', language: 'English', engine: zonosEngineId),
    TtsVoiceInfo(id: 'wyatt', name: 'Wyatt', gender: 'Male', language: 'English', engine: zonosEngineId),
  ];

  @override
  Future<bool> get isAvailable async {
    await _syncModelsPath();
    return supported && await _pack.verify();
  }

  @override
  Future<bool> ensureModelReady({void Function(double)? onProgress}) async {
    await _syncModelsPath();
    return supported && await _pack.install(onProgress);
  }

  Future<void>? _syncModelsPath() {
    final path = _storage.modelsDir.absolute.path;
    if (path == _modelsPath) return null;
    _modelsPath = path;
    _pack = ZonosModelPack(Directory(path));
    return shutdown();
  }

  Future<_ZonosJob?> _start(String text, String voice, ZonosAccent? accent, {required bool device, required int rate}) async {
    text = text.trim();
    if (text.isEmpty) return null;
    if (utf8.encode(text).length > 8192 || text.contains('\u0000')) {
      throw const FormatException('ZONOS3 needs speech text within 8 KB');
    }
    final native = _native;
    if (native == null) throw StateError('ZONOS3 is unavailable in this application bundle');
    final pathChange = _syncModelsPath();
    final epoch = ++_epoch;
    await pathChange;
    await _job?.cancelAndWait();
    await _releasing;
    if (epoch != _epoch) return null;
    final ready = await _pack.verify();
    if (epoch != _epoch) return null;
    if (!ready) throw StateError('Install the verified ZONOS3 model pack first');
    if (_runtime == nullptr) {
      _runtime = using((arena) => native.open(_pack.directory.absolute.path.toNativeUtf8(allocator: arena)));
      if (_runtime == nullptr) throw StateError('Could not open ZONOS3');
    }
    final knownVoice = availableVoices.any((v) => v.id == voice);
    final speaker = knownVoice ? voice : availableVoices.first.id;
    final steering = knownVoice || voice.isEmpty ? accent : null;
    final pointer = using(
      (arena) => native.start(
        _runtime,
        text.toNativeUtf8(allocator: arena),
        speaker.toNativeUtf8(allocator: arena),
        (steering == null ? '' : 'accents_en.${steering.kind.name}').toNativeUtf8(allocator: arena),
        steering?.strength ?? 0,
        rate,
        device ? 1 : 0,
      ),
    );
    if (pointer == nullptr) throw StateError('Could not start ZONOS3 speech');
    return _job = _ZonosJob(native, pointer);
  }

  Future<void> cancel() async {
    _epoch++;
    await _job?.cancelAndWait();
  }

  Future<void> shutdown() => _releasing ??= _close().whenComplete(() => _releasing = null);

  Future<void> _close() async {
    await cancel();
    if (_runtime != nullptr) {
      _native!.close(_runtime);
      _runtime = nullptr;
    }
    _job = null;
  }

  Stream<Uint8List> pcm(String text, String voice, {ZonosAccent? accent, bool device = false, int rate = zonosSampleRate}) async* {
    final job = await _start(text, voice, accent, device: device, rate: rate);
    if (job == null) return;
    try {
      while (job.active) {
        final chunk = job.read();
        if (chunk != null) {
          yield chunk;
        } else if (job.active) {
          await Future<void>.delayed(const Duration(milliseconds: 8));
        }
      }
    } finally {
      await job.cancelAndWait();
    }
  }

  @override
  Future<File?> generateAudio(String text, String voice, double speed, {void Function(double)? onProgress}) => generateWav(text, voice, zonosOutputRate(speed));

  Future<File?> generateWav(String text, String voice, int rate, {ZonosAccent? accent}) async {
    final audio = BytesBuilder(copy: false);
    await for (final chunk in pcm(text, voice, accent: accent)) {
      audio.add(chunk);
    }
    if (audio.length == 0) return null;
    final file = File('${Directory.systemTemp.path}/fpai-zonos3-${DateTime.now().microsecondsSinceEpoch}.wav');
    final header = ByteData(44)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, audio.length + 36, Endian.little)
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
      ..setUint32(40, audio.length, Endian.little);
    return file.writeAsBytes(
      (BytesBuilder(copy: false)
            ..add(header.buffer.asUint8List())
            ..add(audio.takeBytes()))
          .takeBytes(),
    );
  }
}

class _ZonosJob {
  _ZonosJob(this._native, this._pointer);

  final ZonosBindings _native;
  Pointer<Void> _pointer;
  final _buffer = calloc<Int16>(4096);
  Future<void>? _draining;

  bool get active => _pointer != nullptr;

  Uint8List? read() {
    if (!active || _draining != null) return null;
    final count = _native.read(_pointer, _buffer, 4096);
    if (count > 0) return Uint8List.fromList(_buffer.cast<Uint8>().asTypedList(count * 2));
    if (count == -2) return null;
    final error = count == -1 ? _native.error(_pointer).toDartString() : null;
    _release();
    if (error != null) throw StateError(error);
    return null;
  }

  Future<void> cancelAndWait() => _draining ??= _cancelAndWait();

  Future<void> _cancelAndWait() async {
    if (!active) return;
    _native.cancel(_pointer);
    while (_native.read(_pointer, _buffer, 0) == -2) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    _release();
  }

  void _release() {
    _native.free(_pointer);
    _pointer = nullptr;
    calloc.free(_buffer);
  }
}
