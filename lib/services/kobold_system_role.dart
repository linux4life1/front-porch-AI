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

import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/system_role_probe.dart';

class KoboldSystemRole {
  KoboldSystemRole({SystemRoleProbe? probe}) : _probe = probe ?? SystemRoleProbe.instance;

  final SystemRoleProbe _probe;

  String _identity = '';

  String get identity => _identity;

  bool get foldSystemIntoUser => _probe.isSystemDropped(_identity);

  Future<void> arm({
    required String baseUrl,
    required String backendName,
    required StorageService storage,
    required String? modelPath,
    required Future<int?> Function(Future<int?> Function()) runExclusive,
    required void Function(String message) log,
  }) {
    _identity = systemRoleIdentityFor(
      backendName: backendName,
      remoteModelName: storage.backendSettings.remoteModelName,
      modelPath: modelPath ?? storage.backendSettings.kcppsModelPath,
    );
    return _probe.ensureProbed(baseUrl: baseUrl, identity: _identity, runExclusive: runExclusive, log: log);
  }

  void forget() {
    _probe.reset(_identity);
    _identity = '';
  }
}
