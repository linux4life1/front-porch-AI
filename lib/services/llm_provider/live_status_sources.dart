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

import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/live_gen_progress.dart';
import 'package:front_porch_ai/services/llm_provider/backend_type.dart';
import 'package:front_porch_ai/services/lmstudio_log_streamer.dart';
import 'package:front_porch_ai/services/omlx_status_poller.dart';
import 'package:front_porch_ai/services/worker_backend.dart';

class LiveStatusSources {
  LiveStatusSources({required bool Function() isGenerationActive})
    : _omlx = OmlxStatusPoller(isActive: isGenerationActive);

  final OmlxStatusPoller _omlx;
  final LmStudioLogStreamer _lmStudio = LmStudioLogStreamer();

  LiveGenProgress? progressFor(BackendType active, {required LiveGenProgress? kobold}) => switch (active) {
    BackendType.kobold => kobold,
    BackendType.omlx => _omlx.progress,
    BackendType.openRouter => _lmStudio.isRunning ? _lmStudio.progress : null,
  };

  bool get omlxStarted => _omlx.isStarted;

  void sync({required BackendType active, required bool runOmlx, required String mouthUrl, required String workerUrl}) {
    if (runOmlx) {
      _omlx.start(active == BackendType.omlx ? mouthUrl : resolvedLaneApiUrl('omlx', workerUrl));
    } else {
      _omlx.stop();
    }
    final isLocalOpenAi =
        active == BackendType.openRouter && (mouthUrl.contains('localhost') || mouthUrl.contains('127.0.0.1'));
    if (isLocalOpenAi) {
      _startLmStudioIfConfirmed(mouthUrl);
    } else {
      _lmStudio.stop();
    }
  }

  void stop() {
    _omlx.stop();
    _lmStudio.stop();
  }

  Future<void> _startLmStudioIfConfirmed(String apiUrl) async {
    if (_lmStudio.isRunning) return;
    if (LmStudioLogStreamer.lmsBinaryPath() == null) return;
    try {
      final base = apiUrl.replaceFirst(RegExp(r'/v1/?$'), '');
      final resp = await http.get(Uri.parse('$base/api/v0/models')).timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        await _lmStudio.start();
      }
    } catch (_) { /* no-op */ }
  }
}
