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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/download_transfer.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:front_porch_ai/utils/utils.dart';

class DownloadManager extends ChangeNotifier {
  final int maxConcurrent;

  String _targetDir;
  String get targetDir => _targetDir;

  set targetDir(String value) {
    if (value == _targetDir) return;
    _targetDir = value;
    _ensureTargetDir();
  }

  final List<DownloadTask> _queue = [];

  final StreamController<DownloadAction> _actionController =
      StreamController<DownloadAction>.broadcast();

  bool _isProcessing = false;

  List<DownloadTask> get queue => List.unmodifiable(_queue);

  List<DownloadTask> get activeDownloads =>
      _queue.where((t) => t.state.isActive).toList();

  List<DownloadTask> get pendingDownloads =>
      _queue.where((t) => t.state == DownloadTaskState.pending).toList();

  List<DownloadTask> get completedDownloads =>
      _queue.where((t) => t.state == DownloadTaskState.completed).toList();

  List<DownloadTask> get failedDownloads =>
      _queue.where((t) => t.state == DownloadTaskState.failed).toList();

  double get overallProgress {
    final active = activeDownloads;
    if (active.isEmpty) return 0.0;
    final sum = active.fold<double>(0, (s, t) => s + t.progress);
    return sum / active.length;
  }

  double get overallSpeed =>
      activeDownloads.fold<double>(0, (s, t) => s + t.speedBytesPerSec);

  final DownloadTransfer _transfer;

  set headersFor(Map<String, String> Function(Uri url)? value) =>
      _transfer.headersFor = value;

  DownloadManager({
    required String targetDir,
    this.maxConcurrent = 3,
    FreeDiskBytes? freeBytes,
    int segmentMinBytes = 32 * 1024 * 1024,
  }) : _targetDir = targetDir,
       _transfer = DownloadTransfer(
         freeBytes: freeBytes,
         segmentMinBytes: segmentMinBytes,
         progressEvery: progressNotifyInterval,
       ) {
    _ensureTargetDir();
    _startProcessing();
  }

  Future<void> _ensureTargetDir() async {
    final dir = Directory(targetDir);
    if (!dir.isAbsolute) return;
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    } catch (e) {
      debugPrint(
        '[DownloadManager] Could not create models dir "$targetDir": $e',
      );
    }
  }

  void _startProcessing() {
    if (_isProcessing) return;
    _isProcessing = true;
    _actionController.stream.listen(_processQueue);
  }

  void _stopProcessing() {
    _isProcessing = false;
    _actionController.close();
  }

  DownloadTask addDownload({
    required String url,
    required String filename,
    String? repoId,
    String? expectedSha256,
  }) {
    final existingIndex = _queue.indexWhere((t) => t.filename == filename);
    DownloadTask? existing;
    if (existingIndex != -1) {
      existing = _queue[existingIndex];
    }

    if (existing != null) {
      if (existing.state == DownloadTaskState.pending ||
          existing.state == DownloadTaskState.downloading) {
        return existing; // Already in queue
      } else if (existing.state == DownloadTaskState.paused ||
          existing.state == DownloadTaskState.failed) {
        _requeue(existing);
        _actionController.add(const DownloadAction.resume());
        notifyListeners();
        return existing;
      } else if (existing.state == DownloadTaskState.completed) {
        return existing; // Already done
      }
    }

    final task = DownloadTask(
      url: url,
      filename: filename,
      targetDir: targetDir,
      repoId: repoId,
      expectedSha256: expectedSha256,
    );

    _queue.add(task);
    _actionController.add(const DownloadAction.start());
    notifyListeners();
    return task;
  }

  bool pauseDownload(String taskId) {
    final task = _queue.where((t) => t.id == taskId).firstOrNull;
    if (task == null) return false;
    if (task.state != DownloadTaskState.downloading &&
        task.state != DownloadTaskState.verifying) {
      return false;
    }

    task.pause();
    _actionController.add(const DownloadAction.start()); // Process next
    notifyListeners();
    return true;
  }

  bool resumeDownload(String taskId) {
    final task = _queue.where((t) => t.id == taskId).firstOrNull;
    if (task == null) return false;
    if (!task.state.canResume) return false;

    _requeue(task);
    _actionController.add(const DownloadAction.start());
    notifyListeners();
    return true;
  }

  bool cancelDownload(String taskId) {
    final task = _queue.where((t) => t.id == taskId).firstOrNull;
    if (task == null) return false;

    task.cancel();
    _actionController.add(const DownloadAction.start()); // Process next
    notifyListeners();
    return true;
  }

  bool removeDownload(String taskId) {
    final index = _queue.indexWhere((t) => t.id == taskId);
    if (index == -1) return false;

    final task = _queue[index];
    if (task.state.isActive) return false; // Can't remove active downloads

    _queue.removeAt(index);
    notifyListeners();
    return true;
  }

  void pauseAll() {
    for (final task in _queue) {
      if (task.state == DownloadTaskState.downloading ||
          task.state == DownloadTaskState.verifying) {
        task.pause();
      }
    }
    notifyListeners();
  }

  void resumeAll() {
    for (final task in _queue) {
      if (task.state.canResume) {
        _requeue(task);
      }
    }
    _actionController.add(const DownloadAction.start());
    notifyListeners();
  }

  void clearCompleted() {
    _queue.removeWhere((t) => t.state == DownloadTaskState.completed);
    notifyListeners();
  }

  void _requeue(DownloadTask task) {
    task.resume();
    task.state = DownloadTaskState.pending;
  }

  void _processQueue(DownloadAction action) {
    for (final task in _queue.toList()) {
      if (activeDownloads.length >= maxConcurrent) return;
      if (task.state != DownloadTaskState.pending) continue;
      unawaited(_executeDownload(task));
    }
  }

  Future<void> _executeDownload(DownloadTask task) async {
    task.start();
    notifyListeners();

    try {
      final outcome = await _transfer.run(task, onProgress: notifyListeners);
      if (outcome == TransferOutcome.stopped) {
        if (task.state == DownloadTaskState.cancelled) task.restartFromZero();
        return;
      }

      if (task.expectedSha256 != null) {
        task.state = DownloadTaskState.verifying;
        task.progress = 0;
        notifyListeners();
        final size = task.totalBytes;
        final actual = await fileSha256(
          task.tempPath,
          onProgress: (hashed) {
            if (size > 0) task.progress = hashed / size;
            notifyListeners();
          },
        );
        if (task.state != DownloadTaskState.verifying) return;
        if (actual != task.expectedSha256!.toLowerCase()) {
          task.restartFromZero();
          task.fail('Checksum mismatch: the file arrived damaged');
          return;
        }
      }

      task.complete();
      final sha = task.expectedSha256;
      if (sha != null && sha.isNotEmpty) {
        await saveHuggingFaceSha256(task.targetPath, sha);
      } else {
        await deleteModelShaSidecar(task.targetPath);
      }
    } on DownloadSpaceException catch (e) {
      task.fail(e.message);
    } catch (e) {
      task.fail('Download failed: $e');

      if (task.retryCount < task.maxRetries) {
        await Future.delayed(const Duration(seconds: 2));
        if (task.state != DownloadTaskState.failed || !_queue.contains(task)) {
          return;
        }
        task.retry();
        await _executeDownload(task);
        return;
      }
    } finally {
      notifyListeners();
      if (!_actionController.isClosed) {
        _actionController.add(const DownloadAction.start());
      }
    }
  }

  static const progressNotifyInterval = Duration(milliseconds: 100);

  @visibleForTesting
  Future<void> pumpBody(
    DownloadTask task,
    Stream<List<int>> body,
    IOSink sink, {
    required int startOffset,
    required int totalSize,
  }) async {
    try {
      final received = await pumpBytes(
        task,
        body,
        sink,
        startOffset: startOffset,
        totalSize: totalSize,
        onProgress: notifyListeners,
        every: progressNotifyInterval,
      );
      if (received != null) await sink.flush();
    } finally {
      await sink.close();
    }
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopProcessing();
    super.dispose();
  }
}

sealed class DownloadAction {
  const DownloadAction();

  const factory DownloadAction.start() = _StartAction;

  const factory DownloadAction.resume() = _ResumeAction;
}

final class _StartAction extends DownloadAction {
  const _StartAction();
}

final class _ResumeAction extends DownloadAction {
  const _ResumeAction();
}
