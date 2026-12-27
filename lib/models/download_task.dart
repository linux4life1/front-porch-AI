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

import 'dart:io';

import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/utils/utils.dart';

enum DownloadTaskState {
  pending,

  downloading,

  paused,

  completed,

  failed,

  verifying,

  cancelled;

  bool get isActive => this == downloading || this == verifying;

  bool get isTerminal =>
      this == completed || this == failed || this == cancelled;

  bool get canResume => this == paused || this == failed;
}

class DownloadTask {
  final String id;

  final String url;

  final String filename;

  final String? repoId;

  final String targetDir;

  String get targetPath => '$targetDir/$filename';

  String get tempPath => '$targetDir/.$filename.part';

  String get segmentsPath => '$targetDir/.$filename.part.json';

  DownloadTaskState state;

  double progress;

  int bytesDownloaded;

  int totalBytes;

  double speedBytesPerSec;

  int etaSeconds;

  DateTime? pausedAt;

  String? errorMessage;

  int retryCount;

  final int maxRetries;

  final String? expectedSha256;

  int _resumeOffset;

  int _previousBytes;

  DateTime? _previousTime;

  DownloadTask({
    String? id,
    required this.url,
    required this.filename,
    required this.targetDir,
    this.repoId,
    this.expectedSha256,
    this.maxRetries = 3,
  }) : id = id ?? const Uuid().v4(),
       state = DownloadTaskState.pending,
       progress = 0.0,
       bytesDownloaded = 0,
       totalBytes = 0,
       speedBytesPerSec = 0,
       etaSeconds = 0,
       retryCount = 0,
       _resumeOffset = 0,
       _previousBytes = 0;

  factory DownloadTask.fromPartial({
    required String id,
    required String url,
    required String filename,
    required String targetDir,
    required int bytesDownloaded,
    required int totalBytes,
    String? repoId,
    String? expectedSha256,
    int maxRetries = 3,
  }) {
    final task = DownloadTask(
      id: id,
      url: url,
      filename: filename,
      targetDir: targetDir,
      repoId: repoId,
      expectedSha256: expectedSha256,
      maxRetries: maxRetries,
    );
    task.bytesDownloaded = bytesDownloaded;
    task.totalBytes = totalBytes;
    task._resumeOffset = bytesDownloaded;
    task.state = DownloadTaskState.paused;
    task.progress = totalBytes > 0 ? bytesDownloaded / totalBytes : 0.0;
    task.pausedAt = DateTime.now();
    return task;
  }

  String get progressDisplay => '${(progress * 100).toStringAsFixed(1)}%';

  String get totalDisplay => formatBytes(totalBytes);

  String get speedDisplay {
    if (speedBytesPerSec < 1024) {
      return '${speedBytesPerSec.toStringAsFixed(0)} B/s';
    } else if (speedBytesPerSec < 1024 * 1024) {
      return '${(speedBytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(speedBytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }

  String get etaDisplay {
    if (etaSeconds <= 0) return '--:--';
    final minutes = etaSeconds ~/ 60;
    final seconds = etaSeconds % 60;
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      final remainingMinutes = minutes % 60;
      return '${hours}h ${remainingMinutes}m';
    }
    return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  }

  String get statusString {
    switch (state) {
      case DownloadTaskState.pending:
        return 'Queued';
      case DownloadTaskState.downloading:
        return '$progressDisplay — $speedDisplay — ETA: $etaDisplay';
      case DownloadTaskState.paused:
        return 'Paused at $progressDisplay';
      case DownloadTaskState.completed:
        return 'Completed';
      case DownloadTaskState.failed:
        return 'Failed: ${errorMessage ?? "Unknown error"}';
      case DownloadTaskState.verifying:
        return 'Verifying integrity... ${(progress * 100).round()}%';
      case DownloadTaskState.cancelled:
        return 'Cancelled';
    }
  }

  void updateProgress(int newBytesDownloaded, int newTotalBytes) {
    bytesDownloaded = newBytesDownloaded;
    totalBytes = newTotalBytes;
    progress = newTotalBytes > 0 ? newBytesDownloaded / newTotalBytes : 0.0;

    final now = DateTime.now();
    if (_previousTime != null && _previousBytes > 0) {
      final elapsed = now.difference(_previousTime!).inMilliseconds / 1000;
      if (elapsed > 0) {
        final currentSpeed = (newBytesDownloaded - _previousBytes) / elapsed;
        speedBytesPerSec = (speedBytesPerSec * 0.7) + (currentSpeed * 0.3);
      }
    }

    if (speedBytesPerSec > 0 && newTotalBytes > newBytesDownloaded) {
      final remaining = newTotalBytes - newBytesDownloaded;
      etaSeconds = (remaining / speedBytesPerSec).round();
    } else {
      etaSeconds = 0;
    }

    _previousBytes = newBytesDownloaded;
    _previousTime = now;
  }

  void start() {
    _previousBytes = bytesDownloaded;
    _previousTime = DateTime.now();
    state = DownloadTaskState.downloading;
    pausedAt = null;
  }

  void pause() {
    state = DownloadTaskState.paused;
    pausedAt = DateTime.now();
    speedBytesPerSec = 0;
    etaSeconds = 0;
  }

  void resume() {
    try {
      final tempFile = File(tempPath);
      if (tempFile.existsSync()) {
        final existingSize = tempFile.lengthSync();
        if (existingSize > 0) {
          _resumeOffset = existingSize;
          bytesDownloaded = existingSize;
          progress = totalBytes > 0 ? existingSize / totalBytes : 0.0;
        }
      }
    } catch (_) {
      _resumeOffset = 0;
      bytesDownloaded = 0;
      progress = 0.0;
    }

    state = DownloadTaskState.downloading;
    pausedAt = null;
    errorMessage = null;
  }

  bool _finalizing = false;
  bool get finalizing => _finalizing;

  // Once renamed, the file can no longer be paused or cancelled. Keep the
  // task active until observers can safely read its updated metadata.
  Future<void> complete(Future<void> Function() updateMetadata) async {
    _finalizing = true;
    try {
      await File(tempPath).rename(targetPath);
      await updateMetadata();
      state = DownloadTaskState.completed;
      progress = 1.0;
      speedBytesPerSec = 0;
      etaSeconds = 0;
    } finally {
      _finalizing = false;
    }
  }

  void fail(String error) {
    state = DownloadTaskState.failed;
    errorMessage = error;
    speedBytesPerSec = 0;
    etaSeconds = 0;
  }

  void cancel() {
    state = DownloadTaskState.cancelled;
    speedBytesPerSec = 0;
    etaSeconds = 0;

    try {
      final tempFile = File(tempPath);
      if (tempFile.existsSync()) {
        tempFile.deleteSync();
      }
    } catch (_) {
      /* no-op */
    }
  }

  void retry() {
    retryCount++;
    errorMessage = null;

    if (retryCount > maxRetries) {
      fail('Max retries ($maxRetries) exceeded');
      return;
    }

    resume();
  }

  String? get rangeHeader {
    if (_resumeOffset > 0) {
      return 'bytes=$_resumeOffset-';
    }
    return null;
  }

  void restartFromZero() {
    _resumeOffset = 0;
    bytesDownloaded = 0;
    progress = 0.0;
    try {
      for (final path in [tempPath, segmentsPath]) {
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
      }
    } catch (e) {
      errorMessage = 'Could not remove the partial file: $e';
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'filename': filename,
      'repoId': repoId,
      'targetDir': targetDir,
      'state': state.name,
      'progress': progress,
      'bytesDownloaded': bytesDownloaded,
      'totalBytes': totalBytes,
      'pausedAt': pausedAt?.toIso8601String(),
      'errorMessage': errorMessage,
      'retryCount': retryCount,
      'maxRetries': maxRetries,
      'expectedSha256': expectedSha256,
    };
  }

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    return DownloadTask.fromPartial(
      id: json['id'] as String,
      url: json['url'] as String,
      filename: json['filename'] as String,
      targetDir: json['targetDir'] as String,
      bytesDownloaded: json['bytesDownloaded'] as int,
      totalBytes: json['totalBytes'] as int,
      repoId: json['repoId'] as String?,
      expectedSha256: json['expectedSha256'] as String?,
      maxRetries: json['maxRetries'] as int? ?? 3,
    );
  }

  @override
  String toString() => 'DownloadTask($id, $filename, $state, $progressDisplay)';
}
