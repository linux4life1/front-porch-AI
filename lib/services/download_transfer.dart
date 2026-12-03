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

import 'package:http/http.dart' as http;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/segmented_transfer.dart';
import 'package:front_porch_ai/utils/utils.dart';

enum TransferOutcome { finished, stopped }

class DownloadSpaceException implements Exception {
  DownloadSpaceException(this.neededBytes, this.freeBytes, this.dir);

  final int neededBytes;
  final int freeBytes;
  final String dir;

  String get message =>
      'Not enough disk space in $dir: needs ${formatBytes(neededBytes)}, '
      '${formatBytes(freeBytes)} free';

  @override
  String toString() => message;
}

class DownloadTransfer {
  DownloadTransfer({
    this.headersFor,
    FreeDiskBytes? freeBytes,
    this.progressEvery = const Duration(milliseconds: 100),
    this.segmentCount = 8,
    this.segmentMinBytes = 32 * 1024 * 1024,
  }) : freeBytes = freeBytes ?? freeDiskBytes;

  Map<String, String> Function(Uri url)? headersFor;

  final FreeDiskBytes freeBytes;
  final Duration progressEvery;

  final int segmentCount;

  final int segmentMinBytes;

  static const int spareBytes = 512 * 1024 * 1024;

  Future<TransferOutcome> run(DownloadTask task, {required void Function() onProgress}) async {
    final client = http.Client();
    try {
      SegmentPlan? saved;
      try {
        saved = await SegmentPlan.load(task.segmentsPath);
      } on FormatException {
        task.restartFromZero(); // the plan placed the bytes; without it, start over
      }
      if (saved != null) {
        task.totalBytes = saved.total;
        await _ensureSpace(task, saved.total - saved.done, null);
        return await _segmented(task, saved, client, onProgress, null);
      }

      var response = await _send(client, task, task.rangeHeader);
      if (response.statusCode == 416 && task.rangeHeader != null) {
        await response.stream.drain<void>();
        task.restartFromZero();
        response = await _send(client, task, null);
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        await response.stream.drain<void>();
        throw HttpException('HTTP ${response.statusCode} for ${task.url}');
      }

      final total = int.tryParse(response.headers['content-length'] ?? '');
      final ranged = (response.headers['accept-ranges'] ?? '').contains('bytes');
      if (response.statusCode == 200 && ranged && segmentCount > 1 && total != null && total >= 2 * segmentMinBytes) {
        task.totalBytes = total;
        await _ensureSpace(task, total, response);
        await File(task.tempPath).writeAsBytes(const [], flush: true);
        final count = (total ~/ segmentMinBytes).clamp(2, segmentCount);
        return await _segmented(task, SegmentPlan.split(total, count), client, onProgress, response);
      }
      return await _write(task, response, onProgress);
    } finally {
      client.close();
    }
  }

  Future<http.StreamedResponse> _send(http.Client client, DownloadTask task, String? range) {
    final url = Uri.parse(task.url);
    final request = http.Request('GET', url)..headers.addAll(headersFor?.call(url) ?? const {});
    if (range != null) request.headers['Range'] = range;
    return client.send(request);
  }

  Future<TransferOutcome> _segmented(
    DownloadTask task,
    SegmentPlan plan,
    http.Client client,
    void Function() onProgress,
    http.StreamedResponse? first,
  ) async {
    final finished = await SegmentedTransfer(
      task: task,
      plan: plan,
      send: (range) => _send(client, task, range),
      onProgress: onProgress,
      progressEvery: progressEvery,
    ).run(first: first);
    return finished ? TransferOutcome.finished : TransferOutcome.stopped;
  }

  Future<void> _ensureSpace(DownloadTask task, int remaining, http.StreamedResponse? open) async {
    if (remaining <= 0) return;
    final free = await freeBytes(task.targetDir);
    if (free != null && free < remaining + spareBytes) {
      await open?.stream.drain<void>();
      throw DownloadSpaceException(remaining, free, task.targetDir);
    }
  }

  Future<TransferOutcome> _write(DownloadTask task, http.StreamedResponse response, void Function() onProgress) async {
    final length = int.tryParse(response.headers['content-length'] ?? '');
    var startOffset = 0;
    var totalSize = length ?? 0;
    if (response.statusCode == 206) {
      final match = RegExp(r'bytes (\d+)-(\d+)/(\d+)').firstMatch(response.headers['content-range'] ?? '');
      if (match != null) {
        startOffset = int.parse(match.group(1)!);
        totalSize = int.parse(match.group(3)!);
      } else {
        startOffset = task.bytesDownloaded;
        totalSize = startOffset + (length ?? 0);
      }
    }
    if (totalSize > 0) task.totalBytes = totalSize;

    await _ensureSpace(task, totalSize - startOffset, response);

    final sink = File(task.tempPath).openWrite(mode: startOffset > 0 ? FileMode.append : FileMode.write);
    final int received;
    try {
      final pumped = await pumpBytes(
        task,
        response.stream,
        sink,
        startOffset: startOffset,
        totalSize: totalSize,
        onProgress: onProgress,
        every: progressEvery,
      );
      if (pumped == null) return TransferOutcome.stopped;
      received = pumped;
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (totalSize > 0 && received < totalSize) {
      throw HttpException(
        'Connection closed at ${formatBytes(received)} of '
        '${formatBytes(totalSize)}',
      );
    }
    return TransferOutcome.finished;
  }
}

const Duration stallTimeout = Duration(seconds: 60);

Future<int?> pumpBytes(
  DownloadTask task,
  Stream<List<int>> body,
  IOSink sink, {
  required int startOffset,
  required int totalSize,
  required void Function() onProgress,
  required Duration every,
  Duration stall = stallTimeout,
}) async {
  var received = startOffset;
  final sinceTick = Stopwatch()..start();
  await for (final chunk in body.timeout(stall)) {
    if (task.state != DownloadTaskState.downloading) return null;
    sink.add(chunk);
    received += chunk.length;
    task.updateProgress(received, totalSize);
    if (sinceTick.elapsed >= every) {
      sinceTick.reset();
      onProgress();
    }
  }
  task.updateProgress(received, totalSize);
  return received;
}
