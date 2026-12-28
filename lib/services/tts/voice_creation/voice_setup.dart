// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import '../zonos_engine.dart';
import '../zonos_model_pack.dart';
import 'voice_creation_models.dart';
import 'voice_creation_worker.dart';

/// Owns designer packs and coordinates their installation with the renderer.
class VoiceSetup {
  VoiceSetup(this._renderer, this._worker, this._directory, this._modelPack, this._onChanged, this.refresh, this._supported);

  final ZonosEngine _renderer;
  final VoiceCreationWorker _worker;
  final Directory Function() _directory;
  final ZonosModelPack Function(VoiceDesigner, Directory, void Function()) _modelPack;
  final void Function() _onChanged;
  final Future<void> Function() refresh;
  final bool Function() _supported;
  final _installJobs = <VoiceDesigner, Future<bool>>{};
  final _installErrors = <VoiceDesigner, String>{};
  Map<VoiceDesigner, ZonosModelPack> _packs = {};
  bool _disposed = false;
  Future<bool>? _setup;
  VoiceDesigner? _setupProvider;
  bool _cancelSetup = false;
  String? setupError;
  VoiceDesigner? errorProvider;
  void Function()? _cancelOwnedInstall;
  Completer<bool>? _detach;

  Future<bool> _join(Future<bool> job) {
    final detach = _detach = Completer<bool>();
    return Future.any([job, detach.future]).whenComplete(() => _detach = null);
  }

  final _cancelledInstalls = <VoiceDesigner>{};
  Future<bool>? _rendererInstall;
  bool _stopRendererInstall = false;

  ZonosModelStatus get rendererStatus => _renderer.modelStatus;
  ZonosModelStatus? modelStatus(VoiceDesigner provider) {
    if (_installErrors[provider] case final error?) return (phase: ZonosModelPhase.failed, progress: null, error: error);
    return _packs[provider]?.status;
  }

  ZonosModelPack pack(VoiceDesigner provider) => _packs[provider]!;

  void setDirectory(Directory root) {
    for (final pack in _packs.values) {
      pack.cancelInstall();
    }
    _installErrors.clear();
    setupError = null;
    errorProvider = null;
    _packs = {for (final provider in VoiceDesigner.values) provider: _modelPack(provider, root, _onChanged)};
  }

  Iterable<Future<void>> inspect() => _packs.values.map((pack) => pack.inspect());

  Future<void> shutdown() async {
    _disposed = true;
    cancelSetup();
    for (final provider in VoiceDesigner.values) {
      cancelInstall(provider);
    }
    cancelRendererInstall();
    await Future.wait<void>([
      if (_setup case final setup?) setup.then<void>((_) {}),
      for (final job in _installJobs.values) job.then<void>((_) {}),
      if (_rendererInstall case final job?) job.then<void>((_) {}),
    ]);
  }

  bool get settingUp => _setup != null;
  VoiceDesigner? get setupProvider => _setupProvider;
  bool get rendererReady => [ZonosModelPhase.ready, ZonosModelPhase.repair].contains(rendererStatus.phase);

  int remainingBytes(VoiceDesigner provider) =>
      (modelStatus(provider)?.phase == ZonosModelPhase.ready ? 0 : provider.bytes) + (rendererReady ? 0 : ZonosModelPack.totalBytes);

  Future<bool> setup(VoiceDesigner provider) {
    if (_setup != null) return _setup!;
    _setupProvider = provider;
    _cancelSetup = false;
    setupError = null;
    errorProvider = null;
    final job = _setup = _prepare(provider).whenComplete(() {
      _cancelOwnedInstall = null;
      _setup = null;
      _setupProvider = null;
      _onChanged();
    });
    _onChanged();
    return job;
  }

  void cancelSetup() {
    _cancelSetup = true;
    _cancelOwnedInstall?.call();
    if (_detach case final signal? when !signal.isCompleted) signal.complete(false);
  }

  Future<bool> _prepare(VoiceDesigner provider) async {
    try {
      await refresh();
      if (_disposed || _cancelSetup || !_supported()) return false;
      final parent = await _directory().create(recursive: true);
      final capacity = await _worker.capacity(parent);
      final remaining = remainingBytes(provider);
      if (capacity.memory < provider.memoryGiB * (1 << 30)) {
        throw StateError('Free at least ${provider.memoryGiB} GiB of memory before downloading ${provider.label}.');
      }
      if (capacity.disk < remaining) {
        throw StateError('Free ${(remaining / (1 << 30)).toStringAsFixed(2)} GiB of disk space before downloading.');
      }
      if (_disposed || _cancelSetup) return false;
      // Joining a transfer started in Settings does not give the editor
      // ownership of that transfer. Shutdown still stops every job.
      if (modelStatus(provider)?.phase != ZonosModelPhase.ready) {
        final shared = _installJobs[provider];
        if (shared == null) _cancelOwnedInstall = () => cancelInstall(provider);
        final installed = await (shared == null ? install(provider) : _join(shared));
        _cancelOwnedInstall = null;
        if (!installed) return false;
      }
      if (_disposed || _cancelSetup) return false;
      if (rendererReady) return true;
      if (_rendererInstall != null) return await _join(_rendererInstall!);
      if (_renderer.installingModel) return await _join(_renderer.ensureModelReady());
      _cancelOwnedInstall = cancelRendererInstall;
      return await installRenderer() && !_cancelSetup;
    } catch (error) {
      if (_disposed || _cancelSetup) return false;
      errorProvider = provider;
      setupError = error is StateError ? error.message : 'Could not check free memory and disk space. Retry setup.';
      return false;
    }
  }

  Future<bool> install(VoiceDesigner provider) => _installJobs[provider] ??= _install(provider).whenComplete(() {
    _installJobs.remove(provider);
  });

  Future<bool> _install(VoiceDesigner provider) async {
    _cancelledInstalls.remove(provider);
    await refresh();
    if (_disposed || !_supported() || _cancelledInstalls.contains(provider)) return false;
    final pack = _packs[provider]!;
    _installErrors.remove(provider);
    try {
      if (await pack.verify()) return true;
      final parent = await pack.directory.parent.create(recursive: true);
      final capacity = await _worker.capacity(parent);
      if (capacity.memory < provider.memoryGiB * (1 << 30)) {
        throw StateError('Free at least ${provider.memoryGiB} GiB of memory for ${provider.label}.');
      }
      if (capacity.disk < provider.bytes) {
        throw StateError('Free ${(provider.bytes / (1 << 30)).toStringAsFixed(1)} GiB for ${provider.label}.');
      }
      if (_disposed || _cancelledInstalls.contains(provider) || !identical(pack, _packs[provider])) return false;
      return await pack.install(null);
    } on StateError catch (error) {
      if (identical(pack, _packs[provider])) _installErrors[provider] = error.message;
      _onChanged();
      return false;
    } on FileSystemException {
      if (identical(pack, _packs[provider])) _installErrors[provider] = 'Could not access the model download directory.';
      _onChanged();
      return false;
    }
  }

  bool cancelInstall(VoiceDesigner provider) {
    if (_installJobs.containsKey(provider)) _cancelledInstalls.add(provider);
    return (_packs[provider]?.cancelInstall() ?? false) || _installJobs.containsKey(provider);
  }

  bool cancelRendererInstall() {
    _stopRendererInstall = true;
    return _renderer.cancelModelDownload() || _rendererInstall != null;
  }

  Future<bool> installRenderer() => _rendererInstall ??= _installRenderer().whenComplete(() => _rendererInstall = null);

  Future<bool> _installRenderer() async {
    _stopRendererInstall = false;
    await refresh();
    return !_disposed && !_stopRendererInstall && _supported() && await _renderer.ensureModelReady();
  }
}
