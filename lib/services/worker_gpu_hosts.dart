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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_admin_swap.dart';
import 'package:front_porch_ai/services/worker_gpu_swap.dart';

class KoboldProcessHost implements GpuSwapHost {
  KoboldProcessHost({
    required this.baseUrl,
    required this.stopProcess,
    required this.startProcess,
    this.isProcessRunning,
    this.waitUntilReady,
    this.waitForReload,
    this.waitForUnload,
    this.markNotReady,
    this.markLoading,
    this.requestedModelPath,
    this.requestedKcppsPath,
    this.stageConfig,
    this.isResident,
    this.noteLoadedPair,
    this.noteResident,
    this.onEngineContext,
    this.forgetLoadedPair,
    this.onStep,
    this.purpose,
    this.adminRetryAttempts = kKoboldAdminRetryAttempts,
    this.adminRetryDelay = kKoboldAdminRetryDelay,
    KoboldAdminSwapLock? swapLock,
    HttpGpuSwapHost? admin,
    Future<String?> Function()? engineModel,
    Future<int?> Function()? engineContext,
  }) : _admin = admin,
       _engineModel = engineModel ?? (() => koboldEngineModel(baseUrl)),
       _engineContext = engineContext ?? (() => koboldEngineContext(baseUrl)),
       swapLock = swapLock ?? KoboldAdminSwapLock();

  final String baseUrl;
  final Future<void> Function() stopProcess;

  final Future<void> Function() startProcess;
  final bool Function()? isProcessRunning;

  final Future<void> Function()? waitUntilReady;

  final Future<void> Function()? waitForReload;

  final Future<void> Function()? waitForUnload;

  final void Function()? markNotReady;

  final void Function(String step)? markLoading;

  final String? requestedModelPath;

  final String? requestedKcppsPath;

  final Future<KoboldStagedRole> Function()? stageConfig;

  final bool Function(String key)? isResident;

  final FutureOr<void> Function(String modelPath, String kcppsPath)? noteLoadedPair;

  final void Function(String key)? noteResident;

  final void Function(int? context)? onEngineContext;

  final void Function()? forgetLoadedPair;

  final Future<String?> Function() _engineModel;
  final Future<int?> Function() _engineContext;

  final void Function(String step)? onStep;

  final String? purpose;

  final int adminRetryAttempts;
  final Duration adminRetryDelay;
  final KoboldAdminSwapLock swapLock;
  final HttpGpuSwapHost? _admin;

  @override
  String get label {
    final model = requestedModelPath?.trim() ?? '';
    if (model.isEmpty) return 'kobold:$baseUrl';
    return 'kobold:$model';
  }

  bool get _processAlive => isProcessRunning?.call() == true;

  bool get _knownDown => isProcessRunning != null && !_processAlive;

  DateTime? get adminAskedAt => _adminAskedAt;
  DateTime? _adminAskedAt;

  Future<void> _runAdmin(Future<void> Function() action, String op) {
    _adminAskedAt = DateTime.now();
    return koboldAdminRetry(
      action,
      attempts: adminRetryAttempts,
      delay: adminRetryDelay,
      onRetry: (e, n) => debugPrint('[GpuSwap] Kobold admin $op blip, retry $n: $e'),
    );
  }

  @override
  Future<void> unload() async {
    await swapLock.enqueue(() async {
      final admin = _admin;
      if (admin != null && !_knownDown) {
        try {
          await _runAdmin(admin.unload, 'unload');
          markNotReady?.call();
          await waitForUnload?.call();
          return;
        } catch (e) {
          if (koboldAdminErrorIsTimeout(e) && _processAlive) {
            debugPrint(
              '[GpuSwap] Kobold admin unload timed out, process still up '
              '— not stopping: $e',
            );
            markNotReady?.call();
            rethrow;
          }
          if (_processAlive && koboldAdminErrorIsTransient(e)) {
            debugPrint(
              '[GpuSwap] Kobold admin unload missed, process still up '
              '— not stopping: $e',
            );
            markNotReady?.call();
            return;
          }
          debugPrint(
            '[GpuSwap] Kobold admin unload failed '
            '(last-resort process stop): $e',
          );
        }
      } else {
        debugPrint(
          '[GpuSwap] Kobold ${admin == null ? 'admin unavailable' : 'not running'}'
          ' — last-resort process stop',
        );
      }
      await stopProcess();
    });
  }

  @override
  Future<void> restore() async {
    await swapLock.enqueue(() async {
      final staged = await stageConfig?.call();
      if (staged != null && isResident?.call(staged.key) == true) return;

      final model = (staged?.modelPath ?? requestedModelPath ?? '').trim();
      final why = purpose == null ? '' : ' for $purpose';
      final step = model.isEmpty ? 'Loading model$why...' : 'Loading ${p.basename(model)}$why...';
      if (model.isNotEmpty) onStep?.call(step);

      var reloaded = false;
      Object? lastError;
      final admin = _admin;
      if (admin != null && !_knownDown) {
        try {
          await _runAdmin(() => admin.reloadConfig(filename: staged?.filename ?? 'initial_model'), 'restore');
          reloaded = true;
        } catch (e) {
          lastError = e;
          debugPrint(
            '[GpuSwap] Kobold admin restore failed '
            '${_processAlive && koboldAdminErrorIsTransient(e) ? '(process still up — not restarting)' : '(last-resort process restart)'}'
            ': $e',
          );
        }
      } else {
        debugPrint(
          '[GpuSwap] Kobold ${admin == null ? 'admin unavailable' : 'not running'}'
          ' — last-resort process restart',
        );
      }
      if (reloaded) {
        if (staged != null) {
          final loading = markLoading;
          loading != null ? loading(step) : markNotReady?.call();
        }
        await _notePair(staged);
        try {
          await (waitForReload ?? waitUntilReady)?.call();
          await _checkLoaded(staged);
          return;
        } on KoboldSwapTimeout catch (e) {
          if (e.restarted) rethrow;
          lastError = e;
          debugPrint('[GpuSwap] Kobold did not act on the reload: $e');
        }
      }
      final permanent =
          lastError is KoboldSwapTimeout || (lastError != null && !koboldAdminErrorIsTransient(lastError));
      if (!_processAlive || permanent || admin == null) {
        if (_processAlive) await stopProcess();
        await startProcess();
      } else {
        throw lastError ?? StateError('Kobold admin restore missed, process still up');
      }
      await waitUntilReady?.call();
      await _noteLoaded(staged);
    });
  }

  Future<void> _noteLoaded(KoboldStagedRole? staged) async {
    await _notePair(staged);
    if (staged != null) noteResident?.call(staged.key);
  }

  Future<void> _notePair(KoboldStagedRole? staged) async {
    final noted = noteLoadedPair?.call(
      staged?.modelPath ?? requestedModelPath ?? '',
      staged?.kcppsPath ?? requestedKcppsPath ?? '',
    );
    if (noted is Future<void>) await noted;
  }

  Future<void> _checkLoaded(KoboldStagedRole? staged) async {
    if (staged == null) return;
    final model = await _engineModel();
    final ctx = await _engineContext();
    final wanted = staged.contextSize;
    if (!koboldModelNameMatches(model, staged.expectedModel) || (ctx != null && wanted != null && ctx != wanted)) {
      noteResident?.call(''); // nothing is known to be resident
      forgetLoadedPair?.call();
      onEngineContext?.call(ctx);
      throw KoboldSwapFailed(
        'KoboldCpp could not load ${p.basename(staged.modelPath)}; '
        'it went back to ${model ?? 'its startup model'}.',
      );
    }
    noteResident?.call(staged.key);
    if (staged.filename == kStagedChatConfig && ctx != null) {
      onEngineContext?.call(ctx);
    }
  }
}
