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

import 'package:flutter/widgets.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/services/worker_backend.dart';

export 'http_gpu_swap_host.dart';
export 'worker_gpu_hosts.dart';

bool runningUnderFlutterTestBinding() {
  final name = WidgetsBinding.instance.runtimeType.toString();
  return name.contains('TestWidgetsFlutterBinding') || name.contains('AutomatedTestWidgetsFlutterBinding');
}

enum LocalSwapKind { omlx, lmStudio, koboldProcess }

abstract class GpuSwapHost {
  String get label;

  Future<void> unload();

  Future<void> restore();
}

LocalSwapKind? localSwapKindFor({required String backendType, required String apiUrl}) {
  switch (backendType.trim()) {
    case 'omlx':
      return LocalSwapKind.omlx;
    case 'kobold':
      return LocalSwapKind.koboldProcess;
    case 'openRouter':
      final url = resolvedLaneApiUrl('openRouter', apiUrl);
      if (!backendLaneIsLocal('openRouter', url)) return null;
      if (remoteApiUrlIsLmStudio(url)) return LocalSwapKind.lmStudio;
      return null;
    default:
      return null;
  }
}

bool workerLanesShareResident({
  required String mouthType,
  required String mouthUrl,
  required String mouthModel,
  required String workerType,
  required String workerUrl,
  required String workerModel,
  String mouthKcpps = '',
  String workerKcpps = '',
}) {
  if (mouthType.trim() != workerType.trim()) return false;
  final mUrl = resolvedLaneApiUrl(mouthType, mouthUrl);
  final wUrl = resolvedLaneApiUrl(workerType, workerUrl);
  if (normalizeRemoteApiUrl(mUrl) != normalizeRemoteApiUrl(wUrl)) {
    return false;
  }
  if (mouthType.trim() == 'kobold') {
    return normalizeLocalModelPath(mouthModel) == normalizeLocalModelPath(workerModel) &&
        normalizeLocalModelPath(mouthKcpps) == normalizeLocalModelPath(workerKcpps);
  }
  return mouthModel.trim() == workerModel.trim();
}

bool workerGpuSwapSupported({
  required String mouthType,
  required String mouthUrl,
  required String mouthModel,
  required String workerType,
  required String workerUrl,
  required String workerModel,
  String mouthKcpps = '',
  String workerKcpps = '',
}) {
  if (workerBackendIsOff(workerType)) return false;
  final mouthLocal = backendLaneIsLocal(mouthType, resolvedLaneApiUrl(mouthType, mouthUrl));
  final workerLocal = backendLaneIsLocal(workerType, resolvedLaneApiUrl(workerType, workerUrl));
  if (!mouthLocal || !workerLocal) return false;
  if (workerLanesShareResident(
    mouthType: mouthType,
    mouthUrl: mouthUrl,
    mouthModel: mouthModel,
    workerType: workerType,
    workerUrl: workerUrl,
    workerModel: workerModel,
    mouthKcpps: mouthKcpps,
    workerKcpps: workerKcpps,
  )) {
    return true;
  }
  return localSwapKindFor(backendType: mouthType, apiUrl: mouthUrl) != null &&
      localSwapKindFor(backendType: workerType, apiUrl: workerUrl) != null;
}

class GpuSwapOccupancy {
  GpuSwapOccupancy({
    required this.mouth,
    required this.worker,
    this.sameResident = false,
    this.sharedEngine = false,
    this.residentGeneration,
  });

  final GpuSwapHost mouth;
  final GpuSwapHost worker;
  final bool sameResident;

  final bool sharedEngine;

  final int Function()? residentGeneration;
  int? _workerLoadedAt;

  final List<String> steps = [];

  int _depth = 0;
  bool _mouthDown = false;
  bool _busy = false;
  bool _speech = false;
  Future<void> _tail = Future<void>.value();

  bool get isHeld => _depth > 0;

  bool get mouthDown => _mouthDown;

  bool get isBusy => _busy;

  bool get speechHeld => _speech;

  void beginSpeech() => _speech = true;

  void endSpeech() => _speech = false;

  Future<void> _waitSpeech() async {
    while (_speech) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  void _record(String step) {
    steps.add(step);
    debugPrint('[GpuSwap] $step');
  }

  bool get _noSwap => sameResident && !sharedEngine;

  Future<T> hold<T>(Future<T> Function() work) async {
    if (_noSwap) return work();
    await _acquire();
    try {
      return await work();
    } finally {
      await _release();
    }
  }

  Future<void> open() => _noSwap ? Future<void>.value() : _acquire();

  Future<void> close() => _noSwap ? Future<void>.value() : _release();

  Future<void> ensureMouth() {
    if (_noSwap) return Future<void>.value();
    final done = _tail.then((_) => _ensureMouthLocked());
    _tail = done.catchError((_) {});
    return done;
  }

  Future<void> _acquire() {
    final done = _tail.then((_) async {
      await _waitSpeech();
      await _acquireLocked();
    });
    _tail = done.catchError((_) {});
    return done;
  }

  Future<void> _release() {
    final done = _tail.then((_) => _releaseLocked());
    _tail = done.catchError((_) {});
    return done;
  }

  Future<void> _acquireLocked() async {
    _depth++;
    if (sharedEngine) {
      _busy = true;
      try {
        if (!_mouthDown) _record('prepare-worker:${worker.label}');
        _mouthDown = true;
        await worker.restore();
      } catch (e) {
        _depth--;
        try {
          _record('restore-mouth:${mouth.label}');
          await mouth.restore();
        } catch (restoreErr) {
          debugPrint('[GpuSwap] mouth restore after failed acquire: $restoreErr');
        }
        _mouthDown = false;
        rethrow;
      } finally {
        _busy = false;
      }
      return;
    }
    if (_mouthDown) {
      final now = residentGeneration?.call();
      if (now == null || now == _workerLoadedAt) return;
      _record('stale-worker:${worker.label}');
      _mouthDown = false;
    }
    _busy = true;
    try {
      _record('unload-mouth:${mouth.label}');
      await mouth.unload();
      _mouthDown = true;
      _record('prepare-worker:${worker.label}');
      await worker.restore();
      _workerLoadedAt = residentGeneration?.call();
    } catch (e) {
      _depth--;
      try {
        _record('restore-mouth:${mouth.label}');
        await mouth.restore();
      } catch (restoreErr) {
        debugPrint('[GpuSwap] mouth restore after failed acquire: $restoreErr');
      }
      _mouthDown = false;
      rethrow;
    } finally {
      _busy = false;
    }
  }

  Future<void> _releaseLocked() async {
    if (_depth == 0) return;
    _depth--;
  }

  Future<void> _ensureMouthLocked() async {
    if (sharedEngine) {
      _busy = true;
      try {
        if (_mouthDown) _record('restore-mouth:${mouth.label}');
        await mouth.restore();
        _mouthDown = false;
      } finally {
        _busy = false;
      }
      return;
    }
    if (!_mouthDown) return;
    _busy = true;
    try {
      try {
        _record('unload-worker:${worker.label}');
        await worker.unload();
      } catch (e) {
        debugPrint('[GpuSwap] worker unload failed (mouth still restores): $e');
      }
      _record('restore-mouth:${mouth.label}');
      await mouth.restore();
      _mouthDown = false;
    } finally {
      _busy = false;
    }
  }
}
