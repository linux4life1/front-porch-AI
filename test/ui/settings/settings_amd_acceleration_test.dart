// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/services.dart';

import '../../helpers/settings_page_harness.dart';

final _rx6900xt = HardwareInfo(
  gpuName: 'AMD Radeon RX 6900 XT',
  vramMb: 16368,
  ramMb: 64000,
  vendor: 'AMD',
  hasRocm: true,
  linuxDistro: 'debian',
);

List<bool?> _switches(SettingsPageRig rig) {
  final b = rig.store.backendSettings;
  return [b.useCublas, b.useVulkan, b.useMetal, b.useRocm];
}

void main() {
  testWidgets('the first visit saves no acceleration choice and says nothing', (tester) async {
    final rig = await mountSettings(tester, lastUsedIsB: false, hardware: _rx6900xt);
    await openLaunchOptions(tester);
    expect(_switches(rig), [null, null, null, null]);
    expect(find.textContaining('enabled'), findsNothing, reason: 'a toast');
    expect(find.text('Acceleration: Automatic — Vulkan (AMD GPU detected)'), findsOneWidget);
  });

  testWidgets('ROCm switched on, then off, runs Vulkan on the card again', (tester) async {
    final rig = await mountSettings(tester, lastUsedIsB: false, hardware: _rx6900xt);
    await openLaunchOptions(tester);
    final rocm = find.byKey(const ValueKey('use-rocm-switch'));
    await tapVisible(tester, rocm);
    await settle(tester);
    expect(_switches(rig), [null, null, null, true]);
    expect(find.text('Acceleration: ROCm (AMD)'), findsOneWidget);

    await tapVisible(tester, rocm);
    await settle(tester);
    expect(_switches(rig), [null, null, null, null]);
    expect(find.text('Acceleration: Automatic — Vulkan (AMD GPU detected)'), findsOneWidget);
  });
}
