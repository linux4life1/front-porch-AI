// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/backend/backend.dart';
import 'package:front_porch_ai/services/gpu_backend_resolver.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

const String kIntelMacLocalUnsupported =
    'Local inference is not supported on Intel Macs. Only Remote API mode is '
    'available.';

class BackendManager extends ChangeNotifier {
  final StorageService _storageService;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _backendPath;
  Future<void> _looks = Future.value();
  String? _error;

  String _statusMessage = '';
  String? _localVersion;
  int? _localSize;
  late final KoboldReleaseCheck _release = KoboldReleaseCheck(notifyListeners);

  String? _arch;
  final Completer<void> _archRead = Completer<void>();

  final Completer<void> _engineChecked = Completer<void>();
  bool _hasCuda = false;
  final bool _hasAvx2 = cpuHasAvx2();

  bool get useRocm => _useRocm;

  bool get _useRocm => _onLinux && _storageService.backendSettings.useRocm == true;

  GpuBackend get _neededBackend =>
      neededEngineBackend(_storageService.backendSettings, hasCuda: _hasCuda, onMac: _onMac);

  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String? get backendPath => _backendPath;
  String? get error => _error;

  @visibleForTesting
  String get engineDownloadUrl => _getDownloadUrl();
  String get statusMessage => _statusMessage;
  String? get localVersion => _localVersion;
  int? get localSize => _localSize;
  String? get remoteVersion => _release.version;
  int? get remoteAssetSize => _release.assetSize;
  bool get isCheckingVersion => _release.checking;
  String? get versionError => _release.error;

  bool get isUpdateAvailable => engineUpdateAvailable(
    exeName: _getExecutableName(),
    remoteFor: _release.builtFor,
    remoteVersion: _release.version,
    remoteAssetSize: _release.assetSize,
    localVersion: _localVersion,
    localSize: _localSize,
  );

  String get localVersionDisplay => engineVersionDisplay(_localVersion, _localSize);

  bool get isIntelMac => _onMac && _intelCpu;

  bool get _intelCpu => _arch != null && _arch != 'arm64';

  Future<void> get architectureKnown => _archRead.future;

  final bool _onMac;
  final bool _onLinux;
  final Future<String?> Function() _readArch;

  BackendManager(
    this._storageService, {
    @visibleForTesting bool? onMac,
    @visibleForTesting bool? onLinux,
    @visibleForTesting Future<String?> Function()? readArch,
  }) : _onMac = onMac ?? Platform.isMacOS,
       _onLinux = onLinux ?? Platform.isLinux,
       _readArch = readArch ?? _uname {
    _init();
    _storageService.addListener(_onStorageChanged); // React to path changes
    unawaited(_storageService.initialized.then((_) => _settingsLoaded()));
  }

  final EngineChoiceWatch _choice = EngineChoiceWatch();
  void _onStorageChanged() {
    final pickedRocm = _choice.changed(_storageService.rootPath, _neededBackend);
    if (pickedRocm == null) return;
    unawaited(_init().then((_) => pickedRocm ? _fetchChosenEngine() : null));
  }

  void _settingsLoaded() {
    if (_disposed) return;
    if (_choice.loaded(_storageService.rootPath, _neededBackend)) {
      unawaited(_init());
    }
  }

  Future<void> _fetchChosenEngine() async {
    await awaitDownload();
    if (_disposed) return;
    await checkBackendAvailability();
    if (_backendPath == null) await ensureEngineInstalled();
  }

  @override // IMPORTANT
  void dispose() {
    _disposed = true;
    _storageService.removeListener(_onStorageChanged);
    super.dispose();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> _init() async {
    if (!_hasAvx2 && (Platform.isWindows || Platform.isLinux)) {
      print(
        'AG_DEBUG: CPU lacks AVX2 — using KoboldCpp oldpc build '
        '(${_getExecutableName()})',
      );
    }
    if (_onMac && !_archRead.isCompleted) {
      final arch = await _readArch();
      if (!_archRead.isCompleted) {
        _arch = arch;
        _archRead.complete();
        if (_intelCpu) notifyListeners();
      }
    } else if (!_archRead.isCompleted) {
      _archRead.complete();
    }
    if (_onLinux) {
      _hasCuda = await probeCuda();
      print('AG_DEBUG: ROCm binary (user opt-in): $_useRocm');
    }
    final looked = _storageService.rootPath != null;
    await checkBackendAvailability();
    if (_storageService.rootPath != null) await _readLocalVersion();
    if (looked && !_engineChecked.isCompleted) _engineChecked.complete();
    if (UpdateService.isSupported) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('update_auto_check') ?? true) {
        checkForUpdates();
      }
    }
  }

  Future<File?> _findEngine() => findEngineFile(
    binDir: _storageService.binDir.path,
    wanted: _getExecutableName(),
    onLinux: _onLinux,
    backend: _neededBackend,
    avx2: _hasAvx2,
  );

  Future<String?> engineForStart() async {
    if (_storageService.rootPath == null) return backendPath;
    final found = await _findEngine();
    if (found?.path != _backendPath) await checkBackendAvailability();
    return backendPath;
  }

  Future<void> _readLocalVersion([String? exe]) async {
    final v = await readEngineVersion(exe ?? _backendPath);
    _localVersion = v.version;
    _localSize = v.size;
  }

  Future<void> checkBackendAvailability() => _looks = _looks.catchError((_) {}).then((_) => _lookForEngine());

  Future<void> _lookForEngine() async {
    if (_storageService.rootPath == null) return;
    final foundFile = await _findEngine();
    if (foundFile != null) {
      final exe = foundFile.path;
      _backendPath = exe;
      _statusMessage = 'Ready';
      await _readLocalVersion(exe);
      await prepareEngineExecutable(exe);
    } else {
      _backendPath = null;
      _statusMessage = 'Not Installed';
    }
    notifyListeners();
  }

  Future<void> checkForUpdates() => _release.run(rocmRolling: _useRocm, exeName: _getExecutableName);

  Future<void> ensureEngineInstalled() async {
    await architectureKnown;
    if (_isDownloading || _backendPath != null || isIntelMac) return;
    await _storageService.initialized;
    final backendType = _storageService.backendSettings.backendType;
    if (backendType == 'openRouter' || backendType == 'omlx') return;
    await checkBackendAvailability();
    if (_backendPath != null) return; // found an existing binary after all
    await downloadBackend();
  }

  void notify() => notifyListeners();

  Future<void> downloadBackend() => _downloadBackendImpl();

  @visibleForTesting
  static Future<void> swapStagedBinary(File staged, String livePath) => swapStagedEngineBinary(staged, livePath);

  Future<void> _downloadBackendImpl() async {
    await architectureKnown;
    if (_isDownloading) return;
    if (_storageService.rootPath == null) return;

    if (isIntelMac) {
      _error = 'Local inference is not supported on Intel Macs. Please use Remote API mode.';
      _statusMessage = 'Unsupported';
      notify();
      return;
    }

    _isDownloading = true;
    _error = null;
    _downloadProgress = 0.0;
    final what = _useRocm ? 'Downloading the ROCm engine' : 'Downloading';
    _statusMessage = _useRocm ? 'Downloading the ROCm engine…' : 'Initializing download...';
    notify();

    if (_release.builtFor != _getExecutableName()) {
      await awaitVersionCheck();
      if (_release.builtFor != _getExecutableName()) await checkForUpdates();
    }

    try {
      final executableName = _getExecutableName();
      await installEngineBuild(
        binDir: _storageService.binDir,
        exeName: executableName,
        url: engineDownloadUrl,
        label: what,
        onStatus: (status, {progress}) {
          if (progress != null) _downloadProgress = progress;
          _statusMessage = status;
          notify();
        },
        version: () => _release.builtFor == executableName ? _release.version : null,
      );

      _isDownloading = false;
      _downloadProgress = 1.0;
      _statusMessage = 'Finalizing...';
      notify();

      print('AG_DEBUG: Checking backend availability...');
      await Future.delayed(const Duration(milliseconds: 500)); // Brief pause
      await checkBackendAvailability();
      if (UpdateService.isSupported) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('update_auto_check') ?? true) {
          checkForUpdates();
        }
      }
      print('AG_DEBUG: Backend check complete. Status: $_statusMessage');
    } catch (e, stack) {
      _isDownloading = false;
      _error = 'Error: $e';
      _statusMessage = 'Failed';
      notify();
      print('AG_DEBUG: Download fatal error: $e');
      print('AG_DEBUG: Stack: $stack');
    }
  }

  String _getExecutableName() => koboldExecutableName(
    onLinux: _onLinux,
    hasAvx2: _hasAvx2,
    useRocm: _useRocm,
    hasCuda: _hasCuda,
    intelCpu: _intelCpu,
  );

  String _getDownloadUrl() => koboldDownloadUrl(
    onLinux: _onLinux,
    hasAvx2: _hasAvx2,
    useRocm: _useRocm,
    hasCuda: _hasCuda,
    intelCpu: _intelCpu,
  );

  Future<void> get engineChecked => _engineChecked.future;

  Future<void> awaitDownload() => waitWhileBusy(this, () => _isDownloading);

  Future<String?> installedVersion() async {
    final exe = _backendPath;
    if (exe == null) return null;
    return KoboldBinaryVersion.versionFor(exe);
  }

  Future<void> awaitVersionCheck() async {
    if (!_release.checking) return checkForUpdates();
    return waitWhileBusy(this, () => _release.checking);
  }

  Future<({DateTime? until, String? version})> readUpdateSnooze() =>
      readKoboldUpdateSnooze(_storageService.backendSettings.k);

  Future<void> snoozeUpdate(String remoteVersion, {DateTime? now}) =>
      writeKoboldUpdateSnooze(_storageService.backendSettings.k, remoteVersion, now ?? DateTime.now());

  Future<KoboldUpdateGate> updateGate({DateTime? now, @visibleForTesting bool? autoCheck}) async {
    await _storageService.initialized;
    await engineChecked;
    return decideKoboldUpdateGate(
      installed: _backendPath != null && !isIntelMac,
      installedVersion: installedVersion,
      autoCheck: autoCheck,
      awaitVersionCheck: awaitVersionCheck,
      readSnooze: readUpdateSnooze,
      remoteVersion: () => _release.version,
      updateAvailable: () => isUpdateAvailable,
      now: now ?? DateTime.now(),
    );
  }

  @visibleForTesting
  void seedRemoteVersion(String version, {int? assetSize}) {
    _release.version = version;
    _release.assetSize = assetSize;
    _release.builtFor = _getExecutableName();
    notifyListeners();
  }

  Future<String?> removeEngine() async {
    final exe = _backendPath;
    if (exe == null) return null;
    try {
      await deleteEngineFiles(exe);
    } on FileSystemException catch (e) {
      final why = 'KoboldCpp could not be removed: ${e.osError?.message ?? e}';
      _error = why;
      notifyListeners();
      return why;
    }
    _localVersion = null;
    _localSize = null;
    _error = null;
    await checkBackendAvailability();
    return null;
  }
}

Future<String?> _uname() async {
  try {
    final result = await Process.run('uname', ['-m']);
    if (result.exitCode == 0) return result.stdout.toString().trim();
  } on Object catch (e) {
    debugPrint('[Backend] the processor could not be read: $e');
  }
  return null;
}
