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

import 'package:front_porch_ai/services/gpu_backend_resolver.dart';
import 'package:front_porch_ai/services/storage/settings/backend_settings.dart';

GpuBackend neededEngineBackend(BackendSettings b, {required bool hasCuda, required bool onMac}) =>
    GpuBackendResolver.resolve(
      userCublas: b.useCublas,
      userVulkan: b.useVulkan,
      userRocm: b.useRocm,
      userMetal: b.useMetal,
      hasCuda: hasCuda,
      vendor: 'Unknown',
      onMac: onMac,
    );

class EngineChoiceWatch {
  String? _root;
  GpuBackend? _wish;
  bool _loaded = false;

  bool? changed(String? root, GpuBackend wish) {
    if (root == _root && wish == _wish) return null;
    final pickedRocm = _loaded && wish == GpuBackend.rocm && _wish != GpuBackend.rocm;
    _root = root;
    _wish = wish;
    return pickedRocm;
  }

  bool loaded(String? root, GpuBackend wish) {
    final differs = root != _root || wish != _wish;
    _root = root;
    _wish = wish;
    _loaded = true;
    return differs;
  }
}
