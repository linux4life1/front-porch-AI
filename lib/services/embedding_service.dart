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
import 'package:path/path.dart' as p;
import 'package:front_porch_ai/services/embedding/native_embedding_engine.dart';
import 'package:front_porch_ai/services/engine_health.dart';
import 'package:front_porch_ai/services/model_fetch.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class _SetupCancelled implements Exception {
  const _SetupCancelled();
}

class EmbeddingService extends ChangeNotifier {
  final StorageService _storage;
  final NativeEmbeddingEngine _native = NativeEmbeddingEngine();
  ({String model, String vocab})? _files;

  bool _available = false;
  int _dimensions = 0;
  String? _lastEngineError;

  static const String _hfBase = 'https://huggingface.co/nomic-ai/nomic-embed-text-v1.5/resolve/main';

  bool get isAvailable => _available;
  int get dimensions => _dimensions;

  String? get lastEngineError => _lastEngineError;

  bool get modelOnDisk => (_files ??= NativeEmbeddingEngine.resolveModelFiles(_storage.rootPath)) != null;

  Map<String, dynamic> get statusSnapshot => {
    'available': _available,
    'modelOnDisk': modelOnDisk,
    'settingUp': _settingUp,
    'setupProgress': _setupProgress,
    'setupStatus': _setupStatus,
    'setupError': _setupError,
    'lastEngineError': _lastEngineError,
  };

  EmbeddingService(this._storage);

  bool _settingUp = false;
  bool _setupCancelled = false;
  String _setupStatus = '';
  double _setupProgress = -1; // -1 = indeterminate
  String? _setupError;

  bool get isSettingUp => _settingUp;
  String get setupStatus => _setupStatus;
  double get setupProgress => _setupProgress;
  String? get setupError => _setupError;

  void clearSetupError() {
    _setupError = null;
    notifyListeners();
  }

  Future<bool> runSetup() async {
    if (_settingUp) return false;
    _settingUp = true;
    _setupCancelled = false;
    _setupError = null;
    _setupProgress = -1;
    _setupStatus = 'Checking for the embedding model...';
    notifyListeners();

    try {
      _files = NativeEmbeddingEngine.resolveModelFiles(_storage.rootPath);
      if (_files == null) {
        final root = _storage.rootPath;
        if (root == null) {
          throw StateError('storage not initialized');
        }
        final dir = Directory(p.join(root, 'models', 'embeddings', 'nomic-v1_5'));
        await dir.create(recursive: true);
        _setupStatus = 'Downloading embedding model (~550 MB, one time)...';
        _setupProgress = 0;
        notifyListeners();
        await ModelFetch.fetch('$_hfBase/tokenizer.json', File(p.join(dir.path, 'tokenizer.json')));
        if (_setupCancelled) throw const _SetupCancelled();
        await ModelFetch.fetch(
          '$_hfBase/onnx/model.onnx',
          File(p.join(dir.path, 'model.onnx')),
          onProgress: (done, total) {
            if (_setupCancelled) throw const _SetupCancelled();
            if (total > 0) {
              _setupProgress = done / total;
              _setupStatus =
                  'Downloading embedding model... '
                  '${(done / (1024 * 1024)).round()} / '
                  '${(total / (1024 * 1024)).round()} MB';
              notifyListeners();
            }
          },
        );
        _files = NativeEmbeddingEngine.resolveModelFiles(_storage.rootPath);
        if (_files == null) {
          throw StateError(
            'download finished but the model files failed '
            'verification',
          );
        }
      }

      if (_setupCancelled) throw const _SetupCancelled();
      _setupStatus = 'Loading the model (first run takes a moment)...';
      _setupProgress = -1;
      notifyListeners();
      await checkAvailability();
      if (_setupCancelled) throw const _SetupCancelled();
      if (!_available) {
        throw StateError(
          'the engine failed its self-test'
          '${_lastEngineError == null ? '' : ' — $_lastEngineError'}',
        );
      }
      _setupStatus = 'Memory is ready.';
      return true;
    } on _SetupCancelled {
      _setupStatus = 'Setup cancelled.';
      _setupProgress = -1;
      _setupError = null;
      return false;
    } catch (e) {
      _setupError = '$e';
      _setupStatus = 'Setup failed.';
      EngineHealth.instance.reportFailure(EngineHealth.embeddings, 'setup failed: $e');
      return false;
    } finally {
      _settingUp = false;
      notifyListeners();
    }
  }

  void cancelSetup() {
    _setupCancelled = true;
    _native.shutdown();
    notifyListeners();
  }

  bool _checking = false;

  void ensureReady() {
    if (_available || _settingUp || _checking || _setupError != null) return;
    _files = NativeEmbeddingEngine.resolveModelFiles(_storage.rootPath);
    if (_files == null) {
      unawaited(runSetup());
      return;
    }
    unawaited(checkAvailability());
  }

  Future<void> checkAvailability() async {
    if (_checking) return;
    _checking = true;
    debugPrint('[RAG:Embed] ── Checking embedding availability ──');

    try {
      _files = NativeEmbeddingEngine.resolveModelFiles(_storage.rootPath);
      if (_files == null) {
        _available = false;
        debugPrint(
          '[RAG:Embed] ⚠ No embedding model on disk — run RAG setup to '
          'download it',
        );
        notifyListeners();
        return;
      }

      try {
        final result = await _nativeEmbed('test');
        _dimensions = result.length;
        _available = true;
        _lastEngineError = null;
        if (_setupError != null && _setupError!.startsWith('engine self-test failed')) {
          _setupError = null;
        }
        debugPrint(
          '[RAG:Embed] ✅ In-process embeddings available '
          '(${_dimensions}d vectors)',
        );
      } catch (e) {
        _available = false;
        _lastEngineError = '$e';
        _setupError = 'engine self-test failed: $e';
        debugPrint('[RAG:Embed] ✗ In-process engine failed: $e');
        EngineHealth.instance.reportFailure(EngineHealth.embeddings, 'engine self-test failed: $e');
      }
      notifyListeners();
    } finally {
      _checking = false;
    }
  }

  Future<List<double>?> embed(String text) async {
    if (!_available || text.trim().isEmpty) return null;
    final preview = text.length > 80 ? '${text.substring(0, 80)}...' : text;
    final sw = Stopwatch()..start();

    try {
      final result = await _nativeEmbed(text);
      sw.stop();
      EngineHealth.instance.reportNative(EngineHealth.embeddings);
      debugPrint('[RAG:Embed] ✅ ${result.length}d vector in ${sw.elapsedMilliseconds}ms ← "$preview"');
      return result;
    } catch (e) {
      sw.stop();
      debugPrint('[RAG:Embed] ✗ Embedding failed (${sw.elapsedMilliseconds}ms): $e');
      EngineHealth.instance.reportFailure(EngineHealth.embeddings, 'embed failed: $e');
    }
    return null;
  }

  Future<List<double>> _nativeEmbed(String text) =>
      _native.embed(modelPath: _files!.model, vocabPath: _files!.vocab, text: text);

  @override
  void dispose() {
    _native.shutdown();
    super.dispose();
  }
}
