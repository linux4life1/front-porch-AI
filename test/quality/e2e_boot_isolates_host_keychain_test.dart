// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// E2E boot isolation guard: no suite may open the host keystore.
//
// Startup reaches the OS keystore by itself. `WebSearchSettings.load` reads the
// legacy `search_api_key` from FlutterSecureStorage whenever preferences hold
// no key — and a machine with no key still asks on EVERY launch, because the
// prefs short-circuit tests `isNotEmpty`. That was survivable while the plugin
// answered with a catchable PlatformException; under Flutter 3.50.3 the Linux
// libsecret call ends the process instead. PR #831 lost 43 of 46 E2E suites to
// a silent death at `DB_MIGRATION: Migration complete!` (flutter test exit 79,
// no Dart stack, both retries). macOS is the same seam behind a Keychain
// authorization prompt.
//
// Only the suites that never asked survived: the two that seed a
// `search_api_key` pref, the one that mocked the keystore, and the one that
// does not boot the app. Which suites pass therefore depends on the machine
// running them — the property this guard removes.
//
// Two rules:
//   1. isolateHostKeychain() really stands an in-memory keystore in for the
//      platform one, so a sandboxed boot cannot reach libsecret or Keychain.
//   2. every file under integration_test/ that calls app.main(...) calls
//      isolateHostKeychain() first. A new suite that forgets fails here, not in
//      a 40-minute E2E shard on a runner.

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/e2e_sandbox.dart';
import '../helpers/source_ratchet.dart';

/// Call-site lines only: a comment that mentions the seam proves nothing.
bool _isCall(String line, String call) =>
    !line.trimLeft().startsWith('//') && line.trimLeft().startsWith(call);

void main() {
  group('E2E boot keeps the host keystore shut', () {
    test('isolateHostKeychain swaps an in-memory keystore for the platform one', () async {
      isolateHostKeychain();
      const storage = FlutterSecureStorage();

      // The seam is installed, so the boot read of the legacy search_api_key
      // resolves to empty. Without it this read opens the host keystore: a
      // MissingPluginException on a keyring-less host, a real (or prompted)
      // read on a dev machine.
      expect(await storage.read(key: 'search_api_key'), isNull);

      // The stand-in is an unmodifiable in-memory map, so a write throws
      // UnsupportedError. A real keystore would have accepted it, which makes
      // this the assertion that proves no native keystore is in play.
      await expectLater(
        storage.write(key: 'fpai_guard_probe', value: 'kept'),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('every suite that boots the app isolates the keystore first', () {
      final booters = <String>[];
      final offenders = <String>[];

      for (final path in dartFiles('integration_test')) {
        final lines = File(path).readAsLinesSync();
        final bootAt = lines.indexWhere((l) => _isCall(l, 'app.main('));
        if (bootAt < 0) continue;
        booters.add(path);
        final guarded = lines
            .take(bootAt)
            .any((l) => _isCall(l, 'isolateHostKeychain();'));
        if (!guarded) offenders.add(path);
      }

      // The scan finding nothing would pass rule 2 by accident, which is the
      // exact hole the E2E suite glob was widened to close.
      expect(
        booters.length,
        greaterThan(40),
        reason: 'the scan is looking at the real integration_test tree',
      );
      expect(
        offenders,
        isEmpty,
        reason:
            'each file above calls app.main(...) without isolateHostKeychain() '
            'before it. Startup reads the legacy search_api_key from the OS '
            'keystore when prefs hold none; on a Linux runner with no Secret '
            'Service that native call ends the app process. Call the helper in '
            'integration_test/support/e2e_sandbox.dart before app.main().',
      );
    });
  });
}
