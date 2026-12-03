// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';

void main() {
  test('a live call upgrades Off to the fuse-where-safe rule', () {
    expect(
      resolveOneShotMode(mode: OneShotMode.off, isLocal: false, toolSupport: ToolCallSupport.supported, callMode: true),
      isTrue,
      reason:
          'remote + proven tools + live call = one eval round-trip '
          'instead of three of audible silence',
    );
  });

  test('Off stays plain Off outside a call', () {
    for (final isLocal in [true, false]) {
      for (final support in ToolCallSupport.values) {
        expect(
          resolveOneShotMode(mode: OneShotMode.off, isLocal: isLocal, toolSupport: support),
          isFalse,
          reason:
              'text chats keep the user\'s explicit Off '
              '(isLocal=$isLocal, support=$support)',
        );
      }
    }
  });

  test('a call never fuses where Auto would not (local / unproven tools)', () {
    expect(
      resolveOneShotMode(mode: OneShotMode.off, isLocal: true, toolSupport: ToolCallSupport.supported, callMode: true),
      isFalse,
      reason: 'local backends stay multi-call, call or no call',
    );
    for (final support in [ToolCallSupport.untested, ToolCallSupport.unsupported]) {
      expect(
        resolveOneShotMode(mode: OneShotMode.off, isLocal: false, toolSupport: support, callMode: true),
        isFalse,
        reason: 'no proven tools verdict, no fuse ($support)',
      );
    }
  });

  test('On and Auto are untouched by a live call', () {
    for (final callMode in [true, false]) {
      for (final isLocal in [true, false]) {
        expect(
          resolveOneShotMode(
            mode: OneShotMode.on,
            isLocal: isLocal,
            toolSupport: ToolCallSupport.untested,
            callMode: callMode,
          ),
          isTrue,
        );
      }
      expect(
        resolveOneShotMode(
          mode: OneShotMode.auto,
          isLocal: false,
          toolSupport: ToolCallSupport.supported,
          callMode: callMode,
        ),
        isTrue,
      );
      expect(
        resolveOneShotMode(
          mode: OneShotMode.auto,
          isLocal: true,
          toolSupport: ToolCallSupport.supported,
          callMode: callMode,
        ),
        isFalse,
      );
    }
  });
}
