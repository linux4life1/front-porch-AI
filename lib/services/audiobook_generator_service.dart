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

import 'story_narration_service.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class FormattedAudiobook {
  final StoryProject project;
  final File file;
  final String format;

  FormattedAudiobook({required this.project, required this.file, required this.format});
}

class AudiobookGeneratorService extends ChangeNotifier {
  final TtsService _ttsService;
  final StorageService _storageService;

  bool _isGenerating = false;
  double _progress = 0.0;
  String _status = '';

  bool get isGenerating => _isGenerating;
  double get progress => _progress;
  String get status => _status;

  AudiobookGeneratorService(this._ttsService, this._storageService);

  bool _cancelled = false;
  bool _disposed = false;
  static final _jobs = Expando<bool>();

  void stop() {
    if (!_isGenerating || _cancelled) return;
    _cancelled = true;
    _status = 'Cancelling audiobook…';
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = _cancelled = true;
    super.dispose();
  }

  static Iterable<StoryVoiceSegment> passages(StoryProject project) sync* {
    yield StoryVoiceSegment(text: '${project.title}. A story by Front Porch A I.');
    if (project.cast.isNotEmpty) yield StoryVoiceSegment(text: "Starring ${project.cast.map((c) => c.name).join(', ')}.");
    for (int a = 0; a < project.acts.length; a++) {
      final act = project.acts[a];
      yield StoryVoiceSegment(text: 'Act ${act.number}. ${act.title}.');
      final scenes = project.scenes[a] ?? const [];
      for (int i = 0; i < scenes.length; i++) {
        final text = StoryNarrationService.sceneText(project, a, i);
        if (text.trim().isNotEmpty) {
          yield* StoryNarrationService.parseVoiceSegments(text, project.cast, directions: StoryNarrationService.directionsFor(project, a, i));
        }
      }
    }
  }

  bool get busy => _jobs[_ttsService] == true;

  Future<FormattedAudiobook?> generateAudiobook(StoryProject project) async {
    if (_disposed || isGenerating) return null;
    if (busy || !_storageService.ttsSettings.ttsEnabled) {
      _status = busy ? 'Another audiobook is being generated.' : 'Enable text-to-speech to export an audiobook.';
      return null;
    }
    _jobs[_ttsService] = true;
    _cancelled = false;
    _isGenerating = true;
    _progress = 0;
    _status = 'Preparing narration…';
    notifyListeners();
    try {
      final parts = passages(project).toList();
      final total = parts.fold<int>(0, (sum, p) => sum + p.text.length);
      int done = 0;
      final audio = await StoryNarrationService.synthesize(
        parts,
        _ttsService,
        current: () => !_cancelled,
        timed: false,
        progress: (i) {
          done += parts[i - 1].text.length;
          _progress = done / total;
          _status = 'Recording passage $i of ${parts.length}';
          if (!_disposed) notifyListeners();
        },
      );
      if (audio == null) {
        _status = _cancelled ? 'Aborted.' : 'No audio was generated.';
        return null;
      }
      _progress = 1;
      _status = 'Audiobook generation complete!';
      return FormattedAudiobook(project: project, file: audio.file, format: 'wav');
    } catch (error) {
      _status = _cancelled ? 'Aborted.' : 'Could not generate audiobook: $error';
      debugPrint(_status);
      return null;
    } finally {
      _jobs[_ttsService] = null;
      _isGenerating = false;
      if (!_disposed) notifyListeners();
    }
  }
}
