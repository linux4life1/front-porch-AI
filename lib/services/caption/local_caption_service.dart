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
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/caption/smolvlm_engine.dart';
import 'package:front_porch_ai/services/model_fetch.dart';

class LocalCaptionService extends ChangeNotifier {
  LocalCaptionService._();
  static final LocalCaptionService instance = LocalCaptionService._();

  static const String _repoBase = 'https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main';

  static const Map<String, int> _artifacts = {
    'onnx/vision_encoder_quantized.onnx': 98600000,
    'onnx/embed_tokens_int8.onnx': 47300000,
    'onnx/decoder_model_merged_int8.onnx': 365000000,
    'tokenizer.json': 3500000,
  };

  static const String downloadSizeLabel = '~515 MB';

  Directory? _dir;
  bool _downloading = false;
  bool _captioning = false;
  double _downloadProgress = 0;
  String? _lastError;
  bool _cancelRequested = false;

  bool get isDownloading => _downloading;
  bool get isCaptioning => _captioning;
  double get downloadProgress => _downloadProgress;
  String? get lastError => _lastError;

  void configure(String? rootPath) {
    if (rootPath == null || rootPath.isEmpty) return;
    final dir = Directory(p.join(rootPath, 'caption_model'));
    if (_dir?.path == dir.path) return;
    _dir = dir;
  }

  File _fileFor(String artifact) => File(p.join(_dir!.path, p.basename(artifact)));

  static int minBytesFor(int expected) {
    final quarter = expected ~/ 4;
    return quarter < 1024 ? 1024 : quarter;
  }

  bool get isInstalled {
    if (_dir == null) return false;
    for (final e in _artifacts.entries) {
      final f = _fileFor(e.key);
      if (!f.existsSync() || f.lengthSync() < minBytesFor(e.value)) {
        return false;
      }
    }
    return true;
  }

  void purgeImplausibleFiles() {
    if (_dir == null) return;
    for (final e in _artifacts.entries) {
      final f = _fileFor(e.key);
      if (!f.existsSync()) continue;
      if (f.lengthSync() >= minBytesFor(e.value)) continue;
      try {
        f.deleteSync();
      } catch (_) {
        /* no-op */
      }
    }
  }

  Future<bool> download() async {
    if (_dir == null || _downloading) return false;
    _downloading = true;
    _cancelRequested = false;
    _downloadProgress = 0;
    _lastError = null;
    notifyListeners();
    final totalBytes = _artifacts.values.reduce((a, b) => a + b);
    var doneBytes = 0;
    try {
      await _dir!.create(recursive: true);
      for (final entry in _artifacts.entries) {
        final target = _fileFor(entry.key);
        final minBytes = minBytesFor(entry.value);
        if (target.existsSync() && target.lengthSync() >= minBytes) {
          doneBytes += entry.value;
          _downloadProgress = doneBytes / totalBytes;
          notifyListeners();
          continue;
        }
        if (target.existsSync()) {
          try {
            target.deleteSync();
          } catch (_) {
            /* no-op */
          }
        }
        final part = File('${target.path}.part');
        final client = http.Client();
        try {
          final response = await client.send(http.Request('GET', Uri.parse('$_repoBase/${entry.key}')));
          if (response.statusCode != 200) {
            throw HttpException('HTTP ${response.statusCode} for ${entry.key}');
          }
          final sink = part.openWrite();
          var received = 0;
          try {
            await for (final chunk in response.stream) {
              if (_cancelRequested) {
                throw const HttpException('cancelled');
              }
              sink.add(chunk);
              received += chunk.length;
              final newProgress = (doneBytes + received) / totalBytes;
              if (newProgress - _downloadProgress > 0.01) {
                _downloadProgress = newProgress;
                notifyListeners();
              }
            }
          } finally {
            await sink.close();
          }
          final invalid = ModelFetch.validateDownload(receivedBytes: received, expectedBytes: response.contentLength ?? 0, minBytes: minBytes);
          if (invalid != null) {
            throw HttpException('$invalid for ${entry.key}');
          }
          await part.rename(target.path);
          doneBytes += entry.value;
        } finally {
          client.close();
          if (part.existsSync()) {
            try {
              part.deleteSync();
            } catch (_) {
              /* no-op */
            }
          }
        }
      }
      if (!isInstalled) {
        purgeImplausibleFiles();
        throw const HttpException('caption model files failed verification after download');
      }
      _downloadProgress = 1;
      return true;
    } catch (e) {
      _lastError = _cancelRequested ? null : e.toString();
      debugPrint('[LocalCaption] download failed: $e');
      return false;
    } finally {
      _downloading = false;
      notifyListeners();
    }
  }

  void cancelDownload() => _cancelRequested = true;

  Future<void> deleteModel() async {
    if (_dir == null) return;
    try {
      if (_dir!.existsSync()) await _dir!.delete(recursive: true);
    } catch (e) {
      debugPrint('[LocalCaption] delete failed: $e');
    }
    notifyListeners();
  }

  Future<String?> captionImage(String imagePath) async {
    if (!isInstalled || _captioning) return null;
    _captioning = true;
    notifyListeners();
    try {
      final sw = Stopwatch()..start();
      final text = await SmolVlmEngine.caption(modelDirPath: _dir!.path, imagePath: imagePath);
      debugPrint(
        '[LocalCaption] captioned in ${sw.elapsedMilliseconds}ms: '
        '${text == null ? '(failed)' : '"${text.length > 80 ? '${text.substring(0, 80)}…' : text}"'}',
      );
      return text;
    } catch (e) {
      debugPrint('[LocalCaption] caption failed: $e');
      return null;
    } finally {
      _captioning = false;
      notifyListeners();
    }
  }
}
