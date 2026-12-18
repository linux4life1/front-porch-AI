// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sandbox + pump helpers for the E2E suite. See app_smoke_test.dart for the
// isolation contract these enforce.

import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// CI runners (2-core VMs) are several times slower than a dev machine, and
/// every timeout in this suite was tuned locally. All wait helpers multiply
/// their timeouts by this factor; GitHub Actions always sets CI=true.
final int kCiTimeoutScale = Platform.environment['CI'] == 'true' ? 4 : 1;

/// Keeps the host keystore out of a sandboxed boot. Call before `app.main()`.
///
/// Startup reaches the OS keystore on its own: `WebSearchSettings.load` reads
/// the legacy `search_api_key` from [FlutterSecureStorage] whenever
/// preferences hold no key, and the Image Studio CivitAI panel reads its key
/// the same way. A sandboxed boot has no key, so every suite asks the host.
/// That was survivable while the plugin answered with a catchable
/// `PlatformException` — app_smoke logged `keychain read failed` and moved on.
/// Under Flutter 3.50.3 the Linux libsecret call ends the process instead:
/// PR #831 lost 43 of 46 suites to a silent exit at
/// `DB_MIGRATION: Migration complete!` (flutter test exit 79, no Dart stack),
/// and on macOS the same read can sit behind a Keychain authorization prompt.
///
/// [FlutterSecureStorage.setMockInitialValues] swaps the platform instance for
/// an in-memory one, so no native keystore is opened on any OS. Everything else
/// about the boot stays real: database, HTTP backend, windows, files.
///
/// The stand-in is READ-ONLY. `setApiKey` and the CivitAI store write prefs
/// first and attempt the keystore write inside a `try/catch` that logs and
/// keeps the prefs copy — the same path a machine with no keyring already
/// takes — so a suite that saves a key from Settings still sees the value it
/// saved. A suite that asserts on the keystore itself must not use this.
///
/// A suite that boots without this passes on a dev machine with a keyring and
/// dies on a runner, so
/// `test/quality/e2e_boot_isolates_host_keychain_test.dart` fails the diff.
void isolateHostKeychain() =>
    FlutterSecureStorage.setMockInitialValues(const <String, String>{});

/// Redirects every path_provider lookup into [root] so the app cannot touch
/// the real installation. Extends (not implements) PathProviderPlatform so
/// the platform-interface token check accepts it.
class SandboxPathProvider extends PathProviderPlatform {
  SandboxPathProvider(this.root);

  final String root;

  String _dir(String name) =>
      (Directory(p.join(root, name))..createSync(recursive: true)).path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _dir('Documents');

  @override
  Future<String?> getApplicationSupportPath() async =>
      _dir('ApplicationSupport');

  @override
  Future<String?> getLibraryPath() async => _dir('Library');

  @override
  Future<String?> getApplicationCachePath() async => _dir('Caches');

  @override
  Future<String?> getTemporaryPath() async => _dir('tmp');

  @override
  Future<String?> getDownloadsPath() async => _dir('Downloads');
}

/// Real-async equivalent of pumpAndSettle for a live app: boot and post-gen
/// eval chains complete on real async gaps, and the app keeps periodic
/// animations running, so pumpAndSettle would never settle. Pump until
/// [finder] matches or fail.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(minutes: 2),
}) async {
  timeout *= kCiTimeoutScale;
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      // Post-mortem hint: distinguishes "runApp never happened" (tree empty —
      // main() died before runApp) from "app stuck before home" (tree has
      // widgets but never mounted the target).
      fail(
        'Timed out after $timeout waiting for $finder. '
        'Widget tree currently holds ${tester.allWidgets.length} widgets.',
      );
    }
    await _pumpGuarded(tester);
  }
}

/// Pump until [finder] matches NOTHING — the inverse of [pumpUntilFound].
/// Gate on this before interacting BEHIND a dialog: a closing dialog keeps
/// its buttons mounted through the exit animation, so a plain
/// pumpUntilFound('…button…') passes on the DYING dialog instead of the
/// next one, and the modal barrier silently absorbs taps aimed at the
/// page underneath (both observed only on the macOS/Windows E2E smokes;
/// Linux closed within earlier pumps).
Future<void> pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(minutes: 2),
}) async {
  timeout *= kCiTimeoutScale;
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isNotEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      fail(
        'Timed out after $timeout waiting for $finder to disappear; '
        '${finder.evaluate().length} still mounted.',
      );
    }
    await _pumpGuarded(tester);
  }
}

/// One 250ms pump that CANNOT hang: if the binding stops producing frames
/// (the classic cause: a real mouse hover over the live test window wedges
/// the gesture binding's hit-test bookkeeping), fail with the explanation
/// instead of awaiting a frame that never comes.
Future<void> _pumpGuarded(WidgetTester tester) async {
  try {
    await tester
        .pump(const Duration(milliseconds: 250))
        .timeout(const Duration(seconds: 10));
  } on TimeoutException {
    fail(
      'The binding stopped producing frames (pump hung for 10s). This '
      'usually means the physical mouse interacted with the live test '
      'window — keep hands off the machine while the E2E suite runs.',
    );
  }
}

/// Pump until [condition] is true or fail with [describe]. For state that
/// isn't a widget (service fields, fake-server counters).
/// Taps [finder] once it is under the pointer, not just in the tree. A tap
/// during a page change lands on the transition's IgnorePointer and does
/// nothing (the Model Manager tab on Windows, "New Persona" on Windows,
/// "Move to Folder…" on Linux), and the test then waits for a screen the
/// tap never opened.
Future<void> tapWhenHittable(WidgetTester tester, Finder finder) async {
  await pumpUntilFound(tester, finder.hitTestable());
  await tester.tap(finder.hitTestable());
  await tester.pump();
}

Future<void> pumpUntilTrue(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 60),
  // Lazy so the failure message can include live state (service fields,
  // fake-server counters) as of the moment the timeout fired.
  required String Function() describe,
}) async {
  timeout *= kCiTimeoutScale;
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out after $timeout waiting for: ${describe()}');
    }
    await _pumpGuarded(tester);
  }
}
