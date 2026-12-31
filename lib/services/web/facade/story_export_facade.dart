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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/audiobook_generator_service.dart';
import 'package:front_porch_ai/services/epub_generator_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/services/story/story_audio.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class StoryExportFacade {
  StoryExportFacade(this._repo, this._tts, this._storage, this._hub) : _audiobookService = AudiobookGeneratorService(_tts, _storage) {
    _audiobookService.addListener(_onAudiobookProgress);
  }

  final StoryRepository _repo;
  final TtsService _tts;
  final StorageService _storage;
  final StreamHub? _hub;
  final AudiobookGeneratorService _audiobookService;

  bool _loaded = false;

  final Map<String, File> _audiobooks = {};

  String? _generatingId;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    await _repo.loadProjects();
    _loaded = true;
  }

  Future<List<int>?> epub(String id) async {
    await _ensureLoaded();
    final p = _repo.getById(id);
    if (p == null) return null;
    final book = await EpubGeneratorService.generateEpub(p);
    return book?.bytes;
  }

  bool get quotedOnly => _storage.ttsSettings.ttsNarrateQuotedOnly;
  bool get ttsAvailable => _storage.ttsSettings.ttsEnabled;

  Future<bool> startAudiobook(String id) async {
    await _ensureLoaded();
    final p = _repo.getById(id);
    if (p == null || !_storage.ttsSettings.ttsEnabled) return false;
    if (_generatingId != null || _audiobookService.busy) return false;

    _generatingId = id;

    unawaited(() async {
      try {
        final book = await _audiobookService.generateAudiobook(p);
        if (book != null) {
          await _disposeAudiobook(id);
          _audiobooks[id] = book.file;
          _hub?.broadcast({'event': 'story_audiobook_ready', 'id': id});
        } else {
          _hub?.broadcast({'event': 'story_audiobook_error', 'id': id, 'error': _audiobookService.status});
        }
      } catch (e) {
        _hub?.broadcast({'event': 'story_audiobook_error', 'id': id, 'error': '$e'});
      } finally {
        _generatingId = null;
      }
    }());
    return true;
  }

  Map<String, dynamic> audiobookStatus(String id) => {
    'generating': _audiobookService.isGenerating,
    'progress': _audiobookService.progress,
    'status': _audiobookService.status,
    'id': _generatingId,
    'ready': _generatingId != id && audiobookFile(id) != null,
  };

  File? audiobookFile(String id) {
    final f = _audiobooks[id];
    if (f == null || !f.existsSync()) return null;
    if (!_isUnderSystemTemp(f)) return null;
    return f;
  }

  void cancelAudiobook(String id) {
    if (_generatingId == id) _audiobookService.stop();
  }

  Future<StoryAudio?> narrateScene(
    String id,
    int actIndex,
    int sceneIndex, {
    bool scroll = false,
    bool incremental = false,
    int from = 0,
    bool Function()? cancelled,
  }) async {
    await _ensureLoaded();
    if (!_storage.ttsSettings.ttsEnabled) return null;
    final p = _repo.getById(id);
    if (p == null) return null;
    if (actIndex < 0 || actIndex >= p.acts.length) return null;
    final scenes = p.scenes[actIndex] ?? const [];
    if (sceneIndex < 0 || sceneIndex >= scenes.length) return null;

    if (_audiobookService.busy) throw StateError('Audiobook in progress');
    final text = scroll ? p.sceneText(actIndex, sceneIndex) : StoryNarrationService.sceneText(p, actIndex, sceneIndex);
    if (text.trim().isEmpty || from < 0 || from >= text.length) return null;
    return StoryNarrationService.render(
      text,
      p.cast,
      _tts,
      from: from,
      incremental: incremental,
      isCancelled: cancelled,
      directions: StoryNarrationService.directionsFor(p, actIndex, sceneIndex, scroll: scroll),
    );
  }

  void _onAudiobookProgress() {
    _hub?.broadcast({
      'event': 'story_audiobook_status',
      'id': _generatingId,
      'generating': _audiobookService.isGenerating,
      'progress': _audiobookService.progress,
      'status': _audiobookService.status,
    });
  }

  Future<void> _disposeAudiobook(String id) async {
    final old = _audiobooks.remove(id);
    if (old != null && old.existsSync() && _isUnderSystemTemp(old)) {
      try {
        await old.delete();
      } catch (_) {
        /* no-op */
      }
    }
  }

  bool _isUnderSystemTemp(File f) => f.absolute.path.startsWith(Directory.systemTemp.absolute.path);
}
