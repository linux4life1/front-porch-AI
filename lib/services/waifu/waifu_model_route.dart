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

import 'package:path/path.dart' as p;

import '../services.dart';
import '../model_file_check.dart';

import 'waifu_member_model.dart';
import 'waifu_session.dart';

/// Borrow the same GPU lane as story tasks. Never change the saved chat model.
class WaifuModelRoute {
  WaifuModelRoute(this.session, this.provider, this.storage, this.models);
  final WaifuSession session;
  final LLMProvider provider;
  final StorageService? storage;
  final Iterable<String> Function() models;
  // Two workspace pages can briefly overlap during navigation. Keep recovery
  // attached to the engine even if the original page has been disposed.
  static final _pending = Expando<LaneHost>();
  static final _busy = Expando<bool>();
  LaneHost? get _pendingRestore => _pending[provider];

  Future<void> run(
    Future<void> Function() turn,
    void Function(String?) status,
  ) async {
    if (_busy[provider] == true) {
      throw StateError(
        'Another coding turn is still using the model. Resend when it finishes.',
      );
    }
    _busy[provider] = true;
    try {
      await _run(turn, status);
    } finally {
      _busy[provider] = null;
    }
  }

  Future<void> _run(
    Future<void> Function() turn,
    void Function(String?) status,
  ) async {
    final choice = session.modelChoice(session.activeMember);
    if (choice.kind == WaifuMemberModelKind.remote) {
      // A remote teammate backend needs no GPU lane; the per-request provider
      // override routes the turn itself.
      await turn();
      return;
    }
    final path = choice.kind == WaifuMemberModelKind.local ? choice.path : null;
    final engine = provider.activeService;
    if (path == null && _pendingRestore == null) {
      if (engine is KoboldService) {
        return engine.keepLoadedFor(() async {
          _budget();
          await turn();
        });
      }
      return turn();
    }
    final settings = storage;
    if (engine is! KoboldService || settings == null || !provider.isLocal) {
      throw StateError(
        'Select managed KoboldCpp or choose Shared model in this teammate\'s settings.',
      );
    }
    if (provider.gpuSwapBusy ||
        provider.isWorkerLaneHeld ||
        provider.isGenerationActive?.call() == true ||
        engine.isStarting) {
      throw StateError(
        'KoboldCpp is busy. Wait for the current job to finish and resend.',
      );
    }
    if (path != null) {
      if (!models().contains(path)) {
        throw StateError(
          'Choose an installed model for ${session.coworker.name} in this teammate\'s settings.',
        );
      }
      final problem = await ModelFileCheck.validate(path);
      if (problem != null) throw StateError(problem);
    }
    await provider.waitForWorkerLaneIdle(pinSpeech: true);
    try {
      await engine.keepLoadedFor(() async {
        await _restore(status);
        if (path == null) {
          _budget();
          await turn();
          return;
        }
        final chat = resolveKoboldLaunch(settings);
        if (!chat.canLaunch || !engine.isProcessRunning) {
          throw StateError('Start the shared KoboldCpp model first.');
        }
        final preset = path == chat.modelPath
            ? chat.kcppsPath
            : settings.presetSettings.modelPresetMap[path];
        final lane = provider.codingLane(path, preset ?? '');
        if (lane == null) throw StateError('Cannot load ${p.basename(path)}.');
        status('Loading ${p.basename(path)} for ${session.coworker.name}…');
        _pending[provider] = lane;
        try {
          await lane.hold(() async {
            if (!engine.modelReady ||
                engine.loadedModelPath != path ||
                !identical(provider.activeService, engine)) {
              throw StateError(
                'Could not verify ${p.basename(path)}. No task was sent.',
              );
            }
            _budget();
            status(null);
            await turn();
          });
        } finally {
          await _restore(status);
        }
      });
    } finally {
      provider.endMouthSpeech();
      status(null);
    }
  }

  void _budget() {
    final settings = storage;
    if (settings != null) {
      session.contextBudget = session.genSettings.resolveContextSize(settings);
    }
  }

  Future<void> _restore(void Function(String?) status) async {
    final lane = _pendingRestore;
    if (lane == null) return;
    status('Restoring the shared model…');
    try {
      await lane.restore();
      _pending[provider] = null;
    } catch (e) {
      throw StateError(
        'Shared model recovery failed. Check model settings before resending. $e',
      );
    }
  }
}
