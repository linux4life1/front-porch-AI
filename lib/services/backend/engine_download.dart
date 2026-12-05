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
import 'package:path/path.dart' as path;

import 'engine_files.dart';

typedef EngineDownloadStatus = void Function(String status, {double? progress});

Future<int> downloadEngineBinary({required String url, required String savePath, required EngineDownloadStatus onStatus, String label = 'Downloading'}) async {
  final partPath = '$savePath.part';
  print('AG_DEBUG: Download target: $savePath (staging at $partPath)');
  print('AG_DEBUG: Download URL: $url');

  onStatus('Connecting to GitHub...');

  final client = http.Client();
  final request = http.Request('GET', Uri.parse(url));

  print('AG_DEBUG: Sending request...');
  final response = await client.send(request);
  print('AG_DEBUG: Response received. Status: ${response.statusCode}');

  if (response.statusCode != 200) {
    print('AG_DEBUG: Download failed with status ${response.statusCode}');
    client.close();
    throw Exception('Failed to download backend: HTTP ${response.statusCode}');
  }

  final contentLength = response.contentLength ?? 0;
  print('AG_DEBUG: Content length: $contentLength');

  int received = 0;
  final file = File(partPath);
  final sink = file.openWrite();
  bool streamFailed = false;

  onStatus('$label...');

  DateTime startTime = DateTime.now();
  DateTime lastUpdateTime = startTime;
  int lastWebBytes = 0;

  try {
    await for (final chunk in response.stream) {
      sink.add(chunk);
      received += chunk.length;

      final now = DateTime.now();
      if (now.difference(lastUpdateTime).inMilliseconds >= 500) {
        final timeDiff = now.difference(lastUpdateTime).inMilliseconds / 1000.0;
        final bytesDiff = received - lastWebBytes;
        final speed = bytesDiff / timeDiff; // bytes per second

        String speedStr = _formatSpeed(speed);
        String etaStr = '';

        if (contentLength > 0 && speed > 0) {
          final remainingBytes = contentLength - received;
          final remainingSeconds = remainingBytes / speed;
          etaStr = ' - ETA: ${_formatDuration(Duration(seconds: remainingSeconds.round()))}';
        }

        if (contentLength > 0) {
          final progress = received / contentLength;
          onStatus('$label: ${(progress * 100).toStringAsFixed(1)}% ($speedStr)$etaStr', progress: progress);
        } else {
          onStatus('$label: ${(received / 1024 / 1024).toStringAsFixed(1)} MB ($speedStr)');
        }

        lastUpdateTime = now;
        lastWebBytes = received;
      }
    }
    print('AG_DEBUG: Stream verified complete. Received: $received bytes.');
  } catch (e) {
    print('AG_DEBUG: Stream error: $e');
    streamFailed = true;
    rethrow;
  } finally {
    print('AG_DEBUG: Closing file sink...');
    await sink.flush();
    await sink.close();
    client.close();
    print('AG_DEBUG: File sink closed.');
    if (streamFailed) {
      try {
        await file.delete();
      } catch (_) {
        /* no-op */
      }
    }
  }

  if (contentLength > 0 && received < contentLength) {
    print('AG_DEBUG: Download incomplete! Expected $contentLength bytes but received $received bytes.');
    try {
      await file.delete();
    } catch (_) {
      /* no-op */
    }
    throw Exception('Download incomplete: received $received of $contentLength bytes. Please try again.');
  }

  final fileSize = await file.length();
  print('AG_DEBUG: Final file size on disk: $fileSize bytes');
  if (fileSize < 1024 * 1024) {
    print('AG_DEBUG: File suspiciously small ($fileSize bytes), deleting.');
    try {
      await file.delete();
    } catch (_) {
      /* no-op */
    }
    throw Exception('Downloaded file is too small ($fileSize bytes). The download may have failed.');
  }

  await swapStagedEngineBinary(file, savePath);
  return fileSize;
}

Future<void> installEngineBuild({
  required Directory binDir,
  required String exeName,
  required String url,
  required String label,
  required EngineDownloadStatus onStatus,
  required String? Function() version,
}) async {
  print('AG_DEBUG: Starting download process...');
  if (!await binDir.exists()) {
    print('AG_DEBUG: Creating directory ${binDir.path}');
    await binDir.create(recursive: true);
  }
  final fileSize = await downloadEngineBinary(url: url, savePath: path.join(binDir.path, exeName), label: label, onStatus: onStatus);
  await recordEngineVersion(binDir.path, version(), fileSize);
}

Future<void> swapStagedEngineBinary(File staged, String livePath) async {
  try {
    await staged.rename(livePath);
    return;
  } on FileSystemException catch (e) {
    print('AG_DEBUG: Direct rename onto $livePath failed ($e) — retrying');
  }
  try {
    final live = File(livePath);
    if (await live.exists()) await live.delete();
    await staged.rename(livePath);
  } catch (e) {
    print('AG_DEBUG: Could not replace $livePath: $e');
    throw Exception(
      'Could not replace the engine file — it looks like KoboldCpp is still '
      'running. Press Stop on this page, then start the download again.',
    );
  }
}

String _formatSpeed(double bytesPerSec) {
  if (bytesPerSec < 1024) return '${bytesPerSec.toStringAsFixed(1)} B/s';
  if (bytesPerSec < 1024 * 1024) {
    return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
  }
  return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
}

String _formatDuration(Duration d) {
  if (d.inHours > 0) {
    return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
  }
  if (d.inMinutes > 0) {
    return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
  }
  return '${d.inSeconds}s';
}
