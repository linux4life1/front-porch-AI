// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/services.dart';

import '../../helpers/settings_page_harness.dart';

void main() {
  Finder line() => find.text(kKoboldCompressedTurnsFlashOn);

  Future<SettingsPageRig> openLaunchOptions(WidgetTester tester, {required bool flash, required KvQuant cache}) async {
    final rig = await mountSettings(
      tester,
      lastUsedIsB: true,
      before: (rig) async {
        await rig.store.backendSettings.setFlashAttentionEnabled(flash);
        await rig.store.backendSettings.setKvQuant(cache);
      },
    );
    await openTab(tester, 'Advanced');
    await tapVisible(tester, find.text('Advanced Launch Options'));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.text('Flash Attention'), findsOneWidget);
    return rig;
  }

  testWidgets('switched off with an 8-bit cache, the switch says the cache '
      'turns it on', (tester) async {
    await openLaunchOptions(tester, flash: false, cache: KvQuant.q8_0);

    expect(line(), findsOneWidget);
  });

  testWidgets('switched on, or with a full-size cache, nothing more is '
      'said', (tester) async {
    final rig = await openLaunchOptions(tester, flash: true, cache: KvQuant.q4_0);
    expect(line(), findsNothing);

    await tester.runAsync(() => rig.store.backendSettings.setFlashAttentionEnabled(false));
    await settle(tester);
    expect(line(), findsOneWidget, reason: 'switched off: the cache rules');

    await tester.runAsync(() => rig.store.backendSettings.setKvQuant(KvQuant.f16));
    await settle(tester);
    expect(line(), findsNothing, reason: 'a full-size cache: the switch rules');
  });

  testWidgets('on Vulkan, Gemma 4 has its own flash attention switch, off, '
      'under the crash warning', (tester) async {
    final amd = HardwareInfo(gpuName: 'AMD Radeon RX 6900 XT', vramMb: 16368, ramMb: 65536, vendor: 'AMD');
    final rig = await mountSettings(tester, lastUsedIsB: true, hardware: amd);
    await openTab(tester, 'Advanced');
    await tapVisible(tester, find.text('Advanced Launch Options'));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);

    final toggle = find.byKey(const ValueKey('gemma4-vulkan-flash-attention'));
    expect(toggle, findsOneWidget);
    expect(find.text(kKoboldFlashAttentionCrashWarning), findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(rig.store.backendSettings.gemma4VulkanFlashAttention, isFalse);

    await tapVisible(tester, toggle);
    await settle(tester);
    expect(rig.store.backendSettings.gemma4VulkanFlashAttention, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);
  });

  testWidgets('off Vulkan there is no Gemma 4 switch', (tester) async {
    await openLaunchOptions(tester, flash: true, cache: KvQuant.f16);
    expect(find.byKey(const ValueKey('gemma4-vulkan-flash-attention')), findsNothing);
    expect(find.text(kKoboldFlashAttentionCrashWarning), findsNothing);
  });
}
