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
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/hardware/hardware.dart';
import 'package:front_porch_ai/services/hardware/gpu_names.dart' as gpu_names;

export 'package:front_porch_ai/models/hardware_info.dart';

export 'package:front_porch_ai/services/hardware/free_memory.dart';
export 'package:front_porch_ai/services/hardware/linux_gpu.dart';

class HardwareService extends ChangeNotifier {
  HardwareInfo? _hardwareInfo;
  bool _isDetecting = false;

  FreeMemoryMb? freeBeforeEngine;

  HardwareInfo? get hardwareInfo {
    final override = testVramOverrideMb;
    if (override == null) return _hardwareInfo;
    final base = _hardwareInfo?.toJson() ?? {'gpuName': 'E2E Override GPU'};
    return HardwareInfo.fromJson({...base, 'vramMb': override});
  }

  bool get isDetecting => _isDetecting;

  bool _detectedOnce = false;

  Future<HardwareInfo?> whenKnown({Duration timeout = const Duration(seconds: 20)}) async {
    bool settled() => _hardwareInfo != null || _detectedOnce || _disposed;
    if (!settled()) {
      final done = Completer<void>();
      void check() {
        if (settled() && !done.isCompleted) done.complete();
      }

      addListener(check);
      try {
        await done.future.timeout(timeout);
      } on TimeoutException {
        /* no-op */
      } finally {
        removeListener(check);
      }
    }
    return hardwareInfo;
  }

  bool get cpuOnlyLowPerf {
    if (!Platform.isWindows && !Platform.isLinux) return false;
    final info = _hardwareInfo;
    if (info == null) return false;
    if (cpuHasAvx2()) return false;
    return info.vendor != 'Nvidia';
  }

  static String get _cacheKey => isPreRelease ? 'beta_hardware_info_cache' : 'hardware_info_cache';

  HardwareService() {
    _restoreThenDetect();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _restoreThenDetect() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && _hardwareInfo == null) {
        final cached = HardwareInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        if (cached != null && !_disposed) {
          _hardwareInfo = cached;
          StartupTrace.mark('HardwareService: restored cached hardware info');
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('[HardwareService] Could not restore cached info: $e');
    }

    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) detectHardware();
      });
    } catch (_) {
      detectHardware();
    }
  }

  @visibleForTesting
  static int? testVramOverrideMb;

  Future<void> detectHardware() async {
    if (_disposed) return;
    _isDetecting = true;
    notifyListeners();
    final traceStart = DateTime.now();

    await _checkDrivers();
    StartupTrace.mark('HardwareService._checkDrivers');

    try {
      if (Platform.isWindows) {
        _hardwareInfo = await detectWindowsHardware(hasCuda: _hasCuda, hasRocm: _hasRocm);
      } else if (Platform.isLinux) {
        _hardwareInfo = await detectLinuxHardware(hasCuda: _hasCuda, onRocm: (rocm) => _hasRocm = rocm);
      } else if (Platform.isMacOS) {
        _hardwareInfo = await detectMacHardware(hasCuda: _hasCuda, hasRocm: _hasRocm);
      }
    } catch (e) {
      print('Hardware detection failed: $e');
    } finally {
      _isDetecting = false;
      _detectedOnce = true;
      if (!_disposed) notifyListeners();
      StartupTrace.mark(
        'HardwareService.detectHardware DONE in '
        '${DateTime.now().difference(traceStart).inMilliseconds}ms',
      );
      final info = _hardwareInfo;
      if (info != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, jsonEncode(info.toJson()));
        } catch (e) {
          debugPrint('[HardwareService] Could not cache hardware info: $e');
        }
      }
    }
  }

  bool _hasCuda = false;
  bool _hasRocm = false;

  static bool gpuNamesMatch(String a, String b) => gpu_names.gpuNamesMatch(a, b);

  @visibleForTesting
  ({String name, int vramMb, int cards, int smallestMb}) debugParseNvidiaSmi(String stdout) {
    final r = parseNvidiaSmi(stdout);
    return (name: r.name, vramMb: r.vramMb, cards: r.cards, smallestMb: r.smallestMb);
  }

  Future<void> _checkDrivers() async {
    _hasCuda = false;
    _hasRocm = false;

    if (!Platform.isMacOS) {
      final res = await runNvidiaSmi([]);
      if (res != null) _hasCuda = true;
    }
  }
}
