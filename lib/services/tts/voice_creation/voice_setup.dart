// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'voice_creation.dart';

extension VoiceSetup on VoiceCreation {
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
    final job = _setup = _prepare(provider).whenComplete(() {
      _setup = null;
      _setupProvider = null;
      _onChanged();
    });
    _onChanged();
    return job;
  }

  void cancelSetup() {
    _cancelSetup = true;
    for (final provider in VoiceDesigner.values) {
      if (_installJobs.containsKey(provider)) cancelInstall(provider);
    }
    if (_rendererInstall != null) cancelRendererInstall();
  }

  Future<bool> _prepare(VoiceDesigner provider) async {
    try {
      await refresh();
      if (_disposed || _cancelSetup || !supported) return false;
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
      if (modelStatus(provider)?.phase != ZonosModelPhase.ready && !await install(provider)) return false;
      if (_disposed || _cancelSetup) return false;
      return rendererReady || await installRenderer();
    } catch (error) {
      setupError = error is StateError ? error.message : 'Could not check free memory and disk space. Retry setup.';
      return false;
    }
  }

  Future<bool> _startInstall(VoiceDesigner provider) => _installJobs[provider] ??= _install(provider).whenComplete(() {
    _installJobs.remove(provider);
  });

  Future<bool> _install(VoiceDesigner provider) async {
    _cancelledInstalls.remove(provider);
    await refresh();
    if (_disposed || !supported || _cancelledInstalls.contains(provider)) return false;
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

  bool _cancelInstall(VoiceDesigner provider) {
    if (_installJobs.containsKey(provider)) _cancelledInstalls.add(provider);
    return (_packs[provider]?.cancelInstall() ?? false) || _installJobs.containsKey(provider);
  }

  bool _cancelRenderer() {
    _stopRendererInstall = true;
    return _renderer.cancelModelDownload() || _rendererInstall != null;
  }

  Future<bool> _startRenderer() => _rendererInstall ??= _installRenderer().whenComplete(() => _rendererInstall = null);

  Future<bool> _installRenderer() async {
    _stopRendererInstall = false;
    await refresh();
    return !_disposed && !_stopRendererInstall && supported && await _renderer.ensureModelReady();
  }
}
