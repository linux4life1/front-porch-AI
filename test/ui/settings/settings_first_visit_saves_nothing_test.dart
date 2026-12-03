// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/services.dart';

import '../../helpers/settings_page_harness.dart';

final _rtx = HardwareInfo(
  gpuName: 'NVIDIA GeForce RTX 4070',
  vramMb: 12282,
  ramMb: 32000,
  vendor: 'Nvidia',
  hasCuda: true,
  linuxDistro: 'ubuntu',
);

final _mac = HardwareInfo(gpuName: 'Apple M2 Pro', vramMb: 21845, ramMb: 32768, vendor: 'Apple', hasMetal: true);

List<bool?> _switches(SettingsPageRig rig) {
  final b = rig.store.backendSettings;
  return [b.useCublas, b.useVulkan, b.useMetal, b.useRocm];
}

void main() {
  for (final (label, hw, shown) in [
    ('an NVIDIA card', _rtx, 'CUDA (NVIDIA GPU detected)'),
    ('a Mac', _mac, 'Metal (Apple Silicon)'),
  ]) {
    testWidgets('on $label the first visit saves nothing and says nothing', (tester) async {
      final rig = await mountSettings(tester, lastUsedIsB: false, hardware: hw);
      await openLaunchOptions(tester);
      expect(_switches(rig), [null, null, null, null]);
      expect(find.textContaining('enabled'), findsNothing, reason: 'a toast');
      expect(find.text('Acceleration: Automatic — $shown'), findsOneWidget);
    });
  }

  testWidgets('ROCm, switched on before, stays on after a visit', (tester) async {
    final rig = await mountSettings(
      tester,
      lastUsedIsB: false,
      hardware: _rtx,
      before: (rig) => rig.store.backendSettings.setUseRocm(true),
    );
    await openLaunchOptions(tester);
    expect(_switches(rig), [null, null, null, true]);
    expect(find.text('Acceleration: ROCm (AMD)'), findsOneWidget);
  });
}
