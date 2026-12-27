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
import '../tts_playback/speech_direction.dart';
import '../tts_voice_info.dart';
import 'zonos_bindings.dart';
import 'zonos_model_pack.dart';
import 'zonos_voice_catalog.dart';

const zonosSampleRate = 44100;

class ZonosSpeechCancelled implements Exception {
  const ZonosSpeechCancelled();
}

int zonosOutputRate(double speed) => (zonosSampleRate * (speed.isFinite ? speed.clamp(0.5, 2) : 1)).round();

({String voice, ZonosAccent? accent}) resolveZonosVoice(
  List<TtsVoiceInfo> voices, {
  required String? voiceKey,
  required String globalVoice,
  required ZonosAccent? accent,
}) {
  final inherited = voices.any((voice) => voice.id == globalVoice) ? globalVoice : 'savannah';
  if (voiceKey == null || voiceKey.isEmpty) return (voice: inherited, accent: accent);
  if (voices.any((voice) => voice.id == voiceKey)) return (voice: voiceKey, accent: accent);
  return (voice: inherited, accent: null);
}

class ZonosEngine extends TtsEngine {
  ZonosEngine(
    this._storage, {
    this.onModelChanged,
    this.isVoiceReferenced,
    this.isVoiceCommitted,
    this.reserveVoiceActivation,
    this.releaseVoiceActivation,
    this.currentVoiceActivation,
  });

  final void Function()? onModelChanged;
  final Future<bool> Function(String id)? isVoiceReferenced;
  final Future<bool> Function(String id)? isVoiceCommitted;
  final Future<void> Function(String target, String operation, DateTime expiry)? reserveVoiceActivation;
  final Future<void> Function(String operation)? releaseVoiceActivation;
  final Future<String?> Function(String target)? currentVoiceActivation;

  final StorageService _storage;
  late final _native = ZonosBindings.load();
  late ZonosModelPack _pack = _modelPack(_storage.modelsDir);
  late ZonosVoiceCatalog _catalog = _voiceCatalog(_storage.modelsDir);
  List<TtsVoiceInfo> _localVoices = const [];
  late String _modelsPath = _storage.modelsDir.absolute.path;
  Pointer<Void> _runtime = nullptr;
  _ZonosJob? _job;
  int _epoch = 0;
  Future<void>? _releasing;

  ZonosVoiceCatalog _voiceCatalog(Directory directory) => ZonosVoiceCatalog(
    directory,
    isReferenced: isVoiceReferenced,
    isCommitted: isVoiceCommitted,
    reserveActivation: reserveVoiceActivation,
    releaseActivation: releaseVoiceActivation,
    currentActivation: currentVoiceActivation,
  );

  @override
  String get engineName => 'ZONOS3 Mini';
  @override
  String get engineId => zonosEngineId;
  bool get supported => _native != null;
  bool get supportsDelivery => _native?.directed != null && _pack.deliveryReady;
  bool get supportsDraftPreview => _native?.startEmbedding != null;
  bool get hasFiles => supported && _pack.hasFiles;
  bool? get steeringReady => _pack.steeringReady;
  ZonosModelStatus get modelStatus => _pack.status;
  bool get installingModel => _pack.installing;
  bool cancelModelDownload() => _pack.cancelInstall();

  Future<void> checkModelPack() async {
    await _syncModelsPath();
    if (supported) await _pack.inspect();
  }

  ZonosModelPack _modelPack(Directory directory) {
    late final ZonosModelPack pack;
    pack = ZonosModelPack(
      directory,
      onChanged: () {
        if (identical(pack, _pack)) onModelChanged?.call();
      },
    );
    return pack;
  }

  @override
  List<TtsVoiceInfo> get availableVoices => [
    const TtsVoiceInfo(id: 'savannah', name: 'Savannah', gender: 'Female', language: 'English', engine: zonosEngineId),
    const TtsVoiceInfo(id: 'wyatt', name: 'Wyatt', gender: 'Male', language: 'English', engine: zonosEngineId),
    ..._localVoices,
  ];

  @override
  Future<bool> get isAvailable async {
    await _syncModelsPath();
    if (!supported) return false;
    await _pack.refreshAvailability();
    return _pack.verify();
  }

  @override
  Future<bool> ensureModelReady({void Function(double)? onProgress}) {
    final pathChange = _syncModelsPath();
    if (!supported) return Future.value(false);
    if (pathChange == null) return _pack.install(onProgress);
    return pathChange.then((_) => _pack.install(onProgress));
  }

  Future<void>? _syncModelsPath() {
    final path = _storage.modelsDir.absolute.path;
    if (path == _modelsPath) return null;
    _modelsPath = path;
    _pack = _modelPack(Directory(path));
    _catalog = _voiceCatalog(Directory(path));
    _localVoices = const [];
    onModelChanged?.call();
    return shutdown();
  }

  Future<ZonosVoiceCatalog> voiceCatalog() async {
    await _syncModelsPath();
    return _catalog;
  }

  String get globalVoice => _storage.ttsSettings.zonosGlobalVoice;
  Future<bool> isGlobalVoice(String id) => _storage.ttsSettings.isZonosGlobalVoice(id);

  Future<void> refreshVoices() async {
    await _syncModelsPath();
    final catalog = _catalog;
    await _pack.refreshAvailability();
    await catalog.recoverPrepared();
    final voices = await catalog.list();
    if (identical(catalog, _catalog)) _localVoices = voices;
  }

  Future<void> recoverVoice(String? id) async {
    if (id == null || !id.startsWith('zonos-ref-') || availableVoices.any((voice) => voice.id == id)) return;
    await _syncModelsPath();
    final catalog = _catalog;
    try {
      final voices = await catalog.list();
      if (identical(catalog, _catalog)) _localVoices = voices;
    } on FileSystemException catch (error) {
      print('[ZONOS3] Could not read the saved voice catalog: $error');
    }
  }

  Future<TtsVoiceInfo?> importVoice(String name, Uint8List bytes, bool Function() stillOwnsSpeech) async {
    final reference = await parseZonosReference(bytes);
    await _syncModelsPath();
    final catalog = _catalog;
    bool owned() => identical(catalog, _catalog) && stillOwnsSpeech();
    if (!owned()) return null;
    return catalog.import(name: name, reference: reference, owned: owned, prepare: (samples, rate) => _prepare(samples, rate, owned));
  }

  Future<_ZonosJob?> _newJob(Pointer<Void> Function(ZonosBindings native, Pointer<Void> runtime) start, bool Function() owned) async {
    final native = _native;
    if (native == null) throw StateError('ZONOS3 is unavailable in this application bundle');
    if (!owned()) return null;
    final pathChange = _syncModelsPath();
    final epoch = ++_epoch;
    await pathChange;
    await _job?.cancelAndWait();
    await _releasing;
    if (epoch != _epoch || !owned()) return null;
    final ready = await _pack.verify();
    if (epoch != _epoch || !owned()) return null;
    if (!ready) throw StateError('Install the verified ZONOS3 model pack first');
    if (_runtime == nullptr) {
      _runtime = using((arena) => native.open(_pack.directory.absolute.path.toNativeUtf8(allocator: arena)));
      if (_runtime == nullptr) throw StateError('Could not open ZONOS3');
    }
    final pointer = start(native, _runtime);
    if (pointer == nullptr) throw StateError('Could not start ZONOS3 speech');
    return _job = _ZonosJob(native, pointer);
  }

  Future<_ZonosJob?> _start(
    String text,
    String voice,
    ZonosAccent? accent, {
    SpeechLine? delivery,
    required bool device,
    required int rate,
    required bool Function() owned,
  }) async {
    text = text.trim();
    if (text.isEmpty) return null;
    if (utf8.encode(text).length > zonosTextByteLimit || text.contains('\u0000')) {
      throw const FormatException('ZONOS3 needs speech text within 8 KB');
    }
    await _syncModelsPath();
    if (!owned()) return null;
    await recoverVoice(voice);
    final knownVoice = availableVoices.any((v) => v.id == voice);
    final speaker = knownVoice ? voice : availableVoices.first.id;
    final pending = _native?.playEmbedding == null ? null : await _catalog.committedEmbedding(speaker);
    final direction = delivery?.nativeControl;
    final ready = (accent != null || direction != null) && await _pack.verifySteering();
    final steering = ready && (knownVoice || voice.isEmpty) ? accent : null;
    return _newJob(
      (native, runtime) => using((arena) {
        final line = text.toNativeUtf8(allocator: arena);
        final accentKey = (steering?.kind.nativeId ?? '').toNativeUtf8(allocator: arena);
        final dose = steering?.strength ?? 0;
        Pointer<Float> embedding = nullptr;
        if (pending != null) {
          embedding = arena<Float>(192);
          embedding.cast<Uint8>().asTypedList(pending.length).setAll(0, pending);
        }
        final directed = native.directed;
        if (directed != null && direction != null && ready) {
          return directed(
            runtime,
            line,
            speaker.toNativeUtf8(allocator: arena),
            embedding,
            accentKey,
            dose,
            rate,
            device ? 1 : 0,
            direction.id.toNativeUtf8(allocator: arena),
            direction.dose,
          );
        }
        if (pending != null) {
          return native.playEmbedding!(runtime, line, embedding, accentKey, dose, rate, device ? 1 : 0);
        }
        return native.start(runtime, line, speaker.toNativeUtf8(allocator: arena), accentKey, dose, rate, device ? 1 : 0);
      }),
      owned,
    );
  }

  Future<Uint8List?> _prepare(Float32List samples, int rate, bool Function() owned) async {
    final job = await _newJob(
      (native, runtime) => using((arena) {
        final pcm = arena<Float>(samples.length);
        pcm.asTypedList(samples.length).setAll(0, samples);
        return native.prepare(runtime, pcm, samples.length, rate);
      }),
      owned,
    );
    if (job == null) return null;
    try {
      return await job.prepareEmbedding(owned);
    } finally {
      await job.cancelAndWait();
    }
  }

  Future<Uint8List?> prepareDraftVoice(ZonosReference reference, bool Function() owned) => _prepare(reference.samples, reference.rate, owned);

  Future<TtsVoiceInfo?> publishDraftVoice(
    String name,
    ZonosReference reference,
    Uint8List embedding,
    bool Function() owned,
    ({String operation, String scope, String? target, VoiceDraftResume? resume}) publication,
    Future<bool> Function(TtsVoiceInfo) save,
    Future<bool> Function(TtsVoiceInfo) reuse,
    Map<String, Object?> provenance,
  ) async {
    await _syncModelsPath();
    final catalog = _catalog;
    return catalog.publishPrepared(
      name: name,
      reference: reference,
      embedding: embedding,
      owned: () => identical(catalog, _catalog) && owned(),
      operation: publication.operation,
      scope: publication.scope,
      target: publication.target,
      resume: publication.resume,
      save: save,
      reuse: reuse,
      provenance: provenance,
    );
  }

  Future<({String draft, String take, String name})?> pendingDraftVoice(String owner, String target, String operation) async {
    await _syncModelsPath();
    return _catalog.pendingFor(owner, target, operation);
  }

  Future<TtsVoiceInfo?> retryDraftPublication(String operation, String? target, Future<bool> Function(TtsVoiceInfo) save, bool Function() owned) async {
    await _syncModelsPath();
    final catalog = _catalog;
    return catalog.retryPrepared(operation, target, save, () => identical(catalog, _catalog) && owned());
  }

  Future<void> abandonDraftPublication(String scope) async {
    await _syncModelsPath();
    await _catalog.abandonPrepared(scope);
  }

  Future<Uint8List> auditionDraftVoice(String line, Uint8List embedding, ZonosAccent? accent, bool Function() owned) async {
    await _syncModelsPath();
    final steering = accent != null && await _pack.verifySteering() ? accent : null;
    final job = await _newJob(
      (native, runtime) => using((arena) {
        final start = native.startEmbedding;
        if (start == null || embedding.length != 192 * 4) throw StateError('Draft voice audition is unavailable.');
        final input = arena<Float>(192);
        input.cast<Uint8>().asTypedList(embedding.length).setAll(0, embedding);
        return start(
          runtime,
          line.toNativeUtf8(allocator: arena),
          input,
          (steering?.kind.nativeId ?? '').toNativeUtf8(allocator: arena),
          steering?.strength ?? 0,
        );
      }),
      owned,
    );
    if (job == null) throw const ZonosSpeechCancelled();
    final audio = BytesBuilder(copy: false);
    await for (final chunk in _readPcm(job, owned)) {
      if (audio.length + chunk.length > zonosSampleRate * 30 * 2) throw StateError('The audition is too long.');
      audio.add(chunk);
    }
    if (audio.isEmpty || !owned()) throw const ZonosSpeechCancelled();
    return (BytesBuilder(copy: false)
          ..add(zonosWavHeader(audio.length, zonosSampleRate).buffer.asUint8List())
          ..add(audio.takeBytes()))
        .takeBytes();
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

  Stream<Uint8List> pcm(
    String text,
    String voice, {
    ZonosAccent? accent,
    SpeechLine? delivery,
    bool device = false,
    int rate = zonosSampleRate,
    bool Function()? owned,
  }) async* {
    if (text.trim().isEmpty) return;
    final job = await _start(text, voice, accent, delivery: delivery, device: device, rate: rate, owned: owned ?? () => true);
    if (job == null) throw const ZonosSpeechCancelled();
    yield* _readPcm(job, owned);
  }

  Stream<Uint8List> _readPcm(_ZonosJob job, bool Function()? owned) async* {
    try {
      while (job.active) {
        if (owned?.call() == false) throw const ZonosSpeechCancelled();
        final chunk = job.read();
        if (chunk != null) {
          yield chunk;
        } else if (job.active) {
          await Future<void>.delayed(const Duration(milliseconds: 8));
        }
      }
      if (!job.completed) throw const ZonosSpeechCancelled();
    } finally {
      await job.cancelAndWait();
    }
  }

  @override
  Future<File?> generateAudio(String text, String voice, double speed, {void Function(double)? onProgress}) => generateWav(text, voice, zonosOutputRate(speed));

  Future<File?> generateWav(String text, String voice, int rate, {ZonosAccent? accent, bool Function()? owned}) async {
    return saveZonosWav(pcm(text, voice, accent: accent, owned: owned), rate);
  }

  static Future<File?> saveZonosWav(Stream<Uint8List> chunks, int rate) async {
    final audio = BytesBuilder(copy: false);
    await for (final chunk in chunks) {
      audio.add(chunk);
    }
    if (audio.length == 0) return null;
    final file = File('${Directory.systemTemp.path}/fpai-zonos3-${DateTime.now().microsecondsSinceEpoch}.wav');
    final header = zonosWavHeader(audio.length, rate);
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
  bool completed = false;

  Uint8List? read() {
    if (!active || _draining != null) return null;
    final count = _native.read(_pointer, _buffer, 4096);
    if (count > 0) return Uint8List.fromList(_buffer.cast<Uint8>().asTypedList(count * 2));
    if (count == -2) return null;
    completed = count == 0;
    final error = count == -1 ? _native.error(_pointer).toDartString() : null;
    _release();
    if (error != null) throw StateError(error);
    return null;
  }

  Future<Uint8List?> prepareEmbedding(bool Function() owned) async {
    while (active && _draining == null && owned()) {
      final state = _native.read(_pointer, _buffer, 0);
      if (state == -2) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
        continue;
      }
      if (state == -1) throw StateError(_native.error(_pointer).toDartString());
      return using((arena) {
        final output = arena<Float>(192);
        if (_native.embedding(_pointer, output) == 0) return null;
        return Uint8List.fromList(output.cast<Uint8>().asTypedList(192 * 4));
      });
    }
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
