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

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/gpu_backend_resolver.dart';

void main() {
  GpuBackend resolve({
    bool? cublas, bool? vulkan, bool? rocm, bool? metal, bool hasCuda = false, String vendor = 'Unknown',
  }) => GpuBackendResolver.resolve(
    userCublas: cublas, userVulkan: vulkan, userRocm: rocm, userMetal: metal, hasCuda: hasCuda, vendor: vendor,
  );

  group('automatic resolution (all prefs null)', () {
    test('the vendor and driver alone pick the backend, and never ROCm', () {
      expect(
        resolve(hasCuda: true, vendor: 'Nvidia'), GpuBackend.cuda, reason: 'NVIDIA with driver',
      );
      expect(
        resolve(vendor: 'AMD'), GpuBackend.vulkan, reason: 'AMD goes to Vulkan, NEVER ROCm',
      );
      expect(resolve(vendor: 'Intel'), GpuBackend.vulkan);
      expect(
        resolve(vendor: 'Unknown'), GpuBackend.cpu, reason: 'no usable GPU',
      );
    });
  }, skip: Platform.isMacOS ? 'auto resolves to Metal on macOS' : false);

  group('user overrides win', () {
    test(
      'an explicit true beats detection, an explicit all-false is CPU-only, and automatic means every pref null', () {
        expect(
          resolve(rocm: true, hasCuda: true, vendor: 'Nvidia'), GpuBackend.rocm,
        );
        expect(
          resolve(
            cublas: false, vulkan: false, rocm: false, metal: false, hasCuda: true, vendor: 'Nvidia',
          ), GpuBackend.cpu,
        );

        expect(
          GpuBackendResolver.isAutomatic(
            userCublas: null, userVulkan: null, userRocm: null, userMetal: null,
          ), isTrue,
        );
        expect(
          GpuBackendResolver.isAutomatic(
            userCublas: null, userVulkan: false, userRocm: null, userMetal: null,
          ), isFalse,
        );
      },
    );
  });

  group('HSA override mapping', () {
    test(
      'supported archs need no override, consumer RDNA2 and RDNA3 get one, anything else gets no guess', () {
        for (final gfx in [
          'gfx900', 'gfx906', 'gfx90a', 'gfx1030', 'gfx1100',
        ]) {
          expect(
            GpuBackendResolver.hsaOverrideForGfx(gfx), isNull, reason: gfx,
          );
        }
        for (final gfx in ['gfx1031', 'gfx1032', 'gfx1034', 'gfx1035']) {
          expect(
            GpuBackendResolver.hsaOverrideForGfx(gfx), '10.3.0', reason: gfx,
          );
        }
        for (final gfx in ['gfx1101', 'gfx1102', 'gfx1103', 'gfx1150']) {
          expect(
            GpuBackendResolver.hsaOverrideForGfx(gfx), '11.0.0', reason: gfx,
          );
        }
        expect(GpuBackendResolver.hsaOverrideForGfx('gfx803'), isNull);
        expect(GpuBackendResolver.hsaOverrideForGfx('cpu'), isNull);
        expect(GpuBackendResolver.hsaOverrideForGfx(''), isNull);
      },
    );
  });

  // Kept whole: it carries its own multi-line rocminfo fixture.
  test('gfxFromRocminfo yields a family-correct arch on APU+dGPU', () {
    const output = '''
Agent 1
  Name:                    AMD Ryzen 7 7840HS
  Device Type:             CPU
Agent 2
  Name:                    gfx1103
  Marketing Name:          AMD Radeon 780M
  Device Type:             GPU
Agent 3
  Name:                    gfx1100
  Marketing Name:          AMD Radeon RX 7900 XTX
  Device Type:             GPU
''';
    expect(GpuBackendResolver.gfxFromRocminfo(output), 'gfx1103');
    // NOTE: sorted-last picks the highest gfx number. gfx1103 (iGPU) sorts
    // above gfx1100 (dGPU) — both are RDNA3 and map to the same 11.0.0
    // override, so the launch env is correct either way; the officially
    // supported-arch check runs on the same pick.
    expect(
      GpuBackendResolver.hsaOverrideForGfx(
        GpuBackendResolver.gfxFromRocminfo(output)!,
      ), '11.0.0',
    );
    expect(GpuBackendResolver.gfxFromRocminfo('no gpus here'), isNull);
  });
}
