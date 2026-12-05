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

import 'package:front_porch_ai/services/legacy_model_cleanup.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings.dart';

class SettingsFacade {
  SettingsFacade(this._storage, this._llm, {ChatService? chat, UpdateService? update}) : _chat = chat, _update = update;

  final StorageService _storage;
  final LLMProvider _llm;

  final UpdateService? _update;

  final ChatService? _chat;
  ChatService? get boundChat => _chat;

  static const List<String> backends = kWebSettingsBackends;

  String get currentRemoteApiUrl => _storage.backendSettings.remoteApiUrl;

  String get currentWorkerRemoteApiUrl => _storage.workerRemoteApiUrl;

  String get currentWorkerKoboldModelPath => _storage.workerKoboldModelPath ?? '';

  String get currentWorkerKoboldKcppsPath => _storage.workerKoboldKcppsPath ?? '';

  late final SettingsReasoning _reasoning = SettingsReasoning(_storage, _llm);
  late final SettingsSnapshot _snapshot = SettingsSnapshot(_storage, _llm, _reasoning, update: _update);
  late final SettingsWriter _writer = SettingsWriter(_storage, _llm, _reasoning, update: _update);

  Future<void> ensureReasoningResolved() => _reasoning.ensureResolved();

  Map<String, dynamic> read() => _snapshot.build();

  Future<List<String>> spellCheckLanguages() => DesktopSpellCheckService.availableLanguages();

  String? refusal(Map<String, dynamic> body) => _writer.refusal(body);

  Future<void> update(Map<String, dynamic> body) => _writer.update(body);

  Future<Map<String, dynamic>> legacyModels() async {
    final root = _storage.rootPath;
    if (root == null) return {'groups': const [], 'totalBytes': 0};
    final groups = await LegacyModelCleanup.scan(root);
    return {
      'groups': [
        for (final g in groups) {'label': g.label, 'bytes': g.bytes},
      ],
      'totalBytes': groups.fold(0, (sum, g) => sum + g.bytes),
    };
  }

  Future<int> reclaimLegacyModels() async {
    final root = _storage.rootPath;
    if (root == null) return 0;
    return LegacyModelCleanup.reclaim(root);
  }
}
