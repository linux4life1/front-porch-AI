// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../storage/file_publication_lock.dart';

const _revision = '2921b8821772b0bd10a04456863d21abf9d2f283';
typedef ZonosModelAsset = ({int bytes, String sha, String? source});

const _assets = <String, ZonosModelAsset>{
  'backbone-ptq.gguf': (bytes: 663150624, sha: '66fceb6d73a8c30bde80249e4112bb308380ab7f3384fa11c8e4048115e4ceec', source: null),
  'zac-keep2.gguf': (bytes: 452325440, sha: '834e5b70b88294afc3c702a478487e0664dcc6b574c16fc6167d72444aabeafd', source: null),
  'spk-encoder.gguf': (bytes: 45385728, sha: '9539f340b70be246005403b9c254732e180e85e0b3c57fb1973f0d6bc6c59bdc', source: null),
  'steer.gguf': (bytes: 204960, sha: '6e8e3f86e89a09801ce083b9286f43263ec696acfaff72e25aca537aa9efa90c', source: null),
  'savannah.embedding.npy': (
    bytes: 896,
    sha: 'dd81587e66f96fb62da47ef13d5d867de464ca386a83f01b4403cdd19629ca6c',
    source: 'voices/English/Savannah_en-American_F_1.embedding.npy',
  ),
  'wyatt.embedding.npy': (
    bytes: 896,
    sha: 'b39d377b653ebaca6bbd4ecd13c382fe16d81f0cfae27217d9b626e5589a0511',
    source: 'voices/English/Wyatt_en-American_M_1.embedding.npy',
  ),
};

enum ZonosModelPhase { checking, missing, downloading, verifying, ready, repair, failed }

extension ZonosChatStatus on ZonosModelPhase {
  String get chatStatus => switch (this) {
    ZonosModelPhase.ready || ZonosModelPhase.repair => 'Ready for chat.',
    ZonosModelPhase.checking || ZonosModelPhase.verifying => 'Checking ZONOS3 for chat…',
    ZonosModelPhase.downloading => 'Downloading ZONOS3 for chat…',
    ZonosModelPhase.failed => 'Check ZONOS3 in Voice & Media and retry.',
    ZonosModelPhase.missing => 'Install ZONOS3 to hear this voice in chat.',
  };
}

typedef ZonosModelStatus = ({ZonosModelPhase phase, double? progress, String? error});

class ZonosModelPack {
  ZonosModelPack(
    Directory models, {
    this._onChanged,
    Map<String, ZonosModelAsset> assets = _assets,
    Uri? source,
    String packDirectory = 'zonos3-mini-$_revision',
    this._label = 'ZONOS3',
  }) : directory = Directory(p.join(models.path, packDirectory)),
       _files = Map.unmodifiable(assets),
       _source = source ?? Uri.parse('https://huggingface.co/Zyphra/ZONOS3-Mini/resolve/$_revision/gguf/');

  final void Function()? _onChanged;
  final Map<String, ZonosModelAsset> _files;
  final Uri _source;
  final String _label;
  static final totalBytes = _assets.values.fold(0, (int total, asset) => total + asset.bytes);
  ZonosModelStatus _status = (phase: ZonosModelPhase.checking, progress: null, error: null);
  ZonosModelStatus get status => _status;

  void _update(ZonosModelPhase phase, {double? progress, String? error}) {
    final next = (phase: phase, progress: progress, error: error);
    if (_status == next) return;
    _status = next;
    _onChanged?.call();
  }

  Future<void>? _inspecting;

  Future<void> inspect() async {
    if (_installing != null) return;
    await (_inspecting ??= _inspect().whenComplete(() => _inspecting = null));
  }

  Future<void> _inspect() async {
    try {
      await refreshAvailability();
      final valid =
          hasFiles &&
          await verify(
            onChecking: () {
              if (_installing == null && _status.phase != ZonosModelPhase.failed) _update(ZonosModelPhase.checking);
            },
          );
      if (_installing != null) return;
      if (valid && steeringReady == true) {
        _update(ZonosModelPhase.ready);
      } else if (_status.phase != ZonosModelPhase.failed) {
        _update(valid ? ZonosModelPhase.repair : ZonosModelPhase.missing);
      }
    } on FileSystemException catch (error) {
      if (_installing == null) _update(ZonosModelPhase.failed, error: error.toString());
    }
  }

  final Directory directory;
  Future<bool>? _verification;
  String? _verifiedFiles;
  Completer<bool>? _waitingForLock;
  bool get installing => _installing != null;
  Future<bool>? _installing;
  HttpClient? _downloadClient;
  StreamIterator<List<int>>? _incoming;
  HttpClientRequest? _request;
  bool _installCancelled = false;
  bool hasFiles = false;
  bool? steeringReady;
  bool get deliveryReady => _status.phase == ZonosModelPhase.ready && hasFiles && steeringReady == true;

  Future<void> refreshAvailability() async {
    final root = directory;
    var complete = true;
    for (final asset in _files.keys.where((name) => name != 'steer.gguf')) {
      if (!await File(p.join(root.path, asset)).exists()) {
        complete = false;
        break;
      }
    }
    hasFiles = complete;
    await verifySteering();
  }

  Future<bool> verifySteering() async {
    final file = File(p.join(directory.path, 'steer.gguf'));
    final expected = _files['steer.gguf'];
    if (expected == null) return steeringReady = true;
    try {
      return steeringReady = await _matches(file, expected.bytes, expected.sha);
    } on FileSystemException {
      steeringReady = false;
      return false;
    }
  }

  Future<bool> verify({void Function()? onChecking}) async {
    final status = await Future.wait([
      for (final name in _files.keys)
        if (name != 'steer.gguf') File(p.join(directory.path, name)).stat(),
    ]);
    if (status.any((file) => file.type != FileSystemEntityType.file)) return false;
    final signature = status.map((file) => '${file.size}/${file.modified.microsecondsSinceEpoch}/${file.changed.microsecondsSinceEpoch}').join('|');
    if (_verifiedFiles != signature) {
      _verification = null;
      _verifiedFiles = signature;
      onChecking?.call();
    }
    final root = directory;
    final manifest = _files;
    final verification = _verification ??= Isolate.run(() => _verifyCore(root, manifest));
    final result = await verification;
    if (!result && identical(verification, _verification)) _verification = null;
    return result;
  }

  Future<bool> install(void Function(double)? progress) {
    final active = _installing;
    if (active != null) return active;
    _installCancelled = false;
    final job = Future.microtask(() => _install(progress)).whenComplete(() => _installing = null);
    _installing = job;
    _update(ZonosModelPhase.verifying);
    return job;
  }

  bool cancelInstall() {
    if (_installing == null) return false;
    _installCancelled = true;
    final waiting = _waitingForLock;
    if (waiting != null && !waiting.isCompleted) waiting.complete(false);
    _request?.abort();
    unawaited(_incoming?.cancel());
    _downloadClient?.close(force: true);
    return true;
  }

  void _requireInstall() {
    if (_installCancelled) throw StateError('The model download was stopped');
  }

  Future<bool> _install(void Function(double)? progress) async {
    try {
      await _inspecting;
      _requireInstall();
      final parent = await directory.parent.create(recursive: true);
      _requireInstall();
      // The lock may be held by another provider or process. Let a cancelled
      // waiter detach immediately. Its eventual turn must never start a write,
      // even when a fresh install has already reset _installCancelled.
      final waiting = _waitingForLock = Completer<bool>();
      final transfer = withFilePublicationLock(_downloadLock(parent), () async {
        if (waiting.isCompleted) return false;
        _waitingForLock = null;
        _requireInstall();
        return _installFiles(progress);
      });
      final ready = await Future.any([transfer, waiting.future]);
      _requireInstall();
      _update(ready ? ZonosModelPhase.ready : ZonosModelPhase.failed);
      return ready;
    } catch (error) {
      if (_installCancelled) {
        // Filenames alone cannot establish a usable core. Inspect again on
        // the next check, even if the cancelled download was only a repair.
        _update(ZonosModelPhase.missing);
      } else {
        _update(ZonosModelPhase.failed, error: error.toString());
      }
      return false;
    } finally {
      _waitingForLock = null;
    }
  }

  static File _downloadLock(Directory models) => File(p.join(models.path, '.voice-model.lock'));

  // Startup and installs use the same cross-process lock. Never follow links
  // or delete a displaced installed pack as though it were a partial download.
  static Future<void> reclaimDownloads(Directory models) async {
    if (!await models.exists()) return;
    await withFilePublicationLock(_downloadLock(models), () async {
      await for (final item in models.list(followLinks: false)) {
        if (item is Directory && RegExp(r'^\.voice-model-download-[a-zA-Z0-9]+$').hasMatch(p.basename(item.path))) {
          await item.delete(recursive: true);
        }
      }
    });
  }

  static Uri redirectTarget(Uri source, String location) {
    final target = source.resolve(location);
    if (target.scheme != 'https' && !(source.scheme == 'http' && target.scheme == 'http')) {
      throw const HttpException('Refusing an insecure model download redirect.');
    }
    return target;
  }

  Future<HttpClientResponse> _get(HttpClient client, Uri url) async {
    for (var hop = 0; hop <= 5; hop++) {
      _requireInstall();
      final request = _request = await client.getUrl(url);
      _requireInstall();
      request.followRedirects = false;
      final response = await request.close().timeout(const Duration(seconds: 45));
      _request = null;
      _requireInstall();
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (!response.isRedirect || location == null) return response;
      url = redirectTarget(url, location);
      await response.drain<void>().timeout(const Duration(seconds: 45));
    }
    throw const HttpException('Too many model download redirects.');
  }

  Future<bool> _installFiles(void Function(double)? progress) async {
    if (await verify() && await verifySteering()) {
      hasFiles = true;
      progress?.call(1);
      return true;
    }
    _requireInstall();
    _update(ZonosModelPhase.downloading);
    final parent = await directory.parent.create(recursive: true);
    final stage = await parent.createTemp('.voice-model-download-');
    final client = _downloadClient = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      _requireInstall();
      var completed = 0;
      var reported = 0.0;
      final size = _files.values.fold(0, (int total, asset) => total + asset.bytes);
      for (final entry in _files.entries) {
        _requireInstall();
        final source = entry.value.source ?? entry.key;
        final response = await _get(client, _source.resolve(source));
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('$_label download returned HTTP ${response.statusCode}');
        }
        if (response.contentLength != -1 && response.contentLength != entry.value.bytes) {
          throw FileSystemException('Unexpected $_label model file size');
        }
        final target = File(p.join(stage.path, entry.key));
        final sink = await target.open(mode: FileMode.write);
        final input = _incoming = StreamIterator(response);
        try {
          var received = 0;
          _requireInstall();
          while (await input.moveNext().timeout(const Duration(seconds: 45))) {
            _requireInstall();
            final chunk = input.current;
            received += chunk.length;
            if (received > entry.value.bytes) throw FileSystemException('Unexpected $_label model file size');
            final fraction = (completed + received) / size;
            if (fraction - reported >= 0.005 || fraction == 1) {
              reported = fraction;
              progress?.call(fraction);
              if (fraction < 1) _update(ZonosModelPhase.downloading, progress: fraction);
            }
            await sink.writeFrom(chunk);
          }
          _requireInstall();
          await sink.flush();
        } finally {
          _incoming = null;
          await sink.close();
          await input.cancel();
        }
        if (completed + entry.value.bytes == size) _update(ZonosModelPhase.verifying);
        if (!await _matches(target, entry.value.bytes, entry.value.sha)) {
          throw FileSystemException('$_label model file failed its integrity check');
        }
        completed += entry.value.bytes;
      }
      _requireInstall();
      await _activate(stage);
      hasFiles = true;
      steeringReady = true;
      _verifiedFiles = null;
      _verification = null;
      return true;
    } finally {
      _request = null;
      _downloadClient = null;
      client.close(force: true);
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  Future<void> _activate(Directory stage) async {
    if (!await directory.exists()) {
      await stage.rename(directory.path);
      return;
    }
    final holding = await directory.parent.createTemp('.voice-model-replaced-');
    final previous = await directory.rename(p.join(holding.path, 'pack'));
    try {
      await stage.rename(directory.path);
    } catch (_) {
      await previous.rename(directory.path);
      await holding.delete();
      rethrow;
    }
    await holding.delete(recursive: true);
  }

  static Future<bool> _verifyCore(Directory directory, Map<String, ZonosModelAsset> manifest) async {
    try {
      for (final entry in manifest.entries.where((entry) => entry.key != 'steer.gguf')) {
        if (!await _matches(File(p.join(directory.path, entry.key)), entry.value.bytes, entry.value.sha)) return false;
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> _matches(File file, int bytes, String expected) async =>
      await file.exists() && await file.length() == bytes && (await sha256.bind(file.openRead()).first).toString() == expected;
}
