// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Desktop screen-capture harness for local PR screenshots: boots the real app
// against a throwaway sandbox and a fake backend, frames a screen, and writes
// PNGs to build/fpai_captures inside the checkout. It is a camera, not a test.
//
// This lives in integration_test/support/ on purpose - the E2E harness
// carve-out. It holds no assertions: everything either succeeds or calls
// fail() with the reason, and the calling test owns any expect().
//
// Quick start (full template in docs/design/screen-capture-harness.md):
//
//   IntegrationTestWidgetsFlutterBinding.ensureInitialized();
//   testWidgets('capture', (tester) async {
//     final h = await CaptureHarness.boot(tester);
//     await h.waitFor(find.byType(MainLayout));
//     await h.shot('home');
//   });
//
// Run: flutter test integration_test/<your>_test.dart -d windows
//
// Output: the captureDir argument, else FPAI_CAPTURE_DIR, else
// build/fpai_captures in the project root. The resolved path is printed at boot, and
// captures.md beside the PNGs is ready to paste into a PR's Screenshots.

import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/legacy.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/main.dart' as app;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';

import 'e2e_sandbox.dart';
import 'fake_backend.dart';

/// A booted, sandboxed app plus the camera pointed at its window.
///
/// One instance per capture test. [boot] registers cleanup as a teardown as
/// soon as it creates the sandbox, so the fake server and temp sandbox never
/// outlive the test even when boot fails partway or the body throws.
class CaptureHarness {
  CaptureHarness._({
    required this.tester,
    required this.context,
    required this.db,
    required this.groupRepository,
    required this.storage,
    required this.backend,
    required this.dir,
    required Directory sandbox,
    required FlutterExceptionHandler? previousOnError,
  }) : _sandbox = sandbox,
       _previousOnError = previousOnError;

  final WidgetTester tester;

  /// The [MainLayout] element, for Provider lookups the harness does not
  /// already expose.
  final BuildContext context;

  final AppDatabase db;
  final GroupChatRepository groupRepository;
  final StorageService storage;
  final FakeBackendServer backend;

  /// Where PNGs and captures.md land. Created at boot.
  final Directory dir;

  final Directory _sandbox;
  final FlutterExceptionHandler? _previousOnError;
  final List<File> _shots = [];
  bool _closed = false;

  /// The PNGs written this run, oldest first.
  List<File> get shots => List.unmodifiable(_shots);

  /// Boot the sandboxed app and point the camera at it.
  ///
  /// [prefs] is merged over the safe capture defaults (realism and Needs on,
  /// update check and LLMerta import off, fake OpenAI-compatible backend).
  /// [replyPieces] is the fake's streamed chat answer.
  ///
  /// With no [windowSize] the window goes full screen (best effort - window
  /// managers clamp to the work area); pass a size for reproducible frames.
  /// [guardPort] refuses to run while something answers on 127.0.0.1:5001, so
  /// the app under test can never treat a real KoboldCpp as a zombie.
  static Future<CaptureHarness> boot(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    List<String> replyPieces = const [
      'Two voices on the porch ',
      'answering in turn.',
    ],
    String? captureDir,
    Size? windowSize,
    bool fullScreen = true,
    bool guardPort = true,
  }) async {
    IntegrationTestWidgetsFlutterBinding.instance.framePolicy =
        LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

    if (guardPort) await _refusePort5001();

    final sandbox = Directory.systemTemp.createTempSync('fpai_capture_');
    // Registered before anything else can fail, so a boot that dies partway
    // still drops the sandbox and stops the fake backend. Once boot succeeds,
    // [close] owns that cleanup instead.
    final boot = _BootResources(sandbox);
    addTearDown(boot.cleanUpIfUnfinished);
    PathProviderPlatform.instance = SandboxPathProvider(sandbox.path);
    final backend = boot.backend = await FakeBackendServer.start(
      replyPieces: replyPieces,
    );

    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'import_llmerta_porch_memories': false,
      'realism_default': true,
      'needs_sim_default': true,
      'passage_of_time_default': true,
      'backend_type': 'openRouter',
      'remote_api_url': '${backend.baseUrl}/v1',
      'remote_model_name': 'smoke-model',
      ...prefs,
    });

    isolateHostKeychain();
    app.main(const []);
    await pumpUntilFound(tester, find.byType(MainLayout));

    try {
      await windowManager.setAlwaysOnTop(true);
      if (windowSize != null) {
        await windowManager.setSize(windowSize);
      } else if (fullScreen) {
        await windowManager.setFullScreen(true);
      }
      await windowManager.blur();
    } catch (e) {
      debugPrint('[capture] window placement skipped: $e');
    }
    await tester.pump(const Duration(seconds: 2));

    // A REAL mouse hover over the live test window trips a framework hit-test
    // bookkeeping assert. That is physical input colliding with the synthetic
    // test pointer, not app behaviour; downgrade exactly that one error.
    final previousOnError = FlutterError.onError;
    boot.previousOnError = previousOnError;
    boot.errorHandlerReplaced = true;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains(
        'unexpectedly has a HitTestResult',
      )) {
        return;
      }
      (previousOnError ?? FlutterError.presentError)(details);
    };

    final ctx = tester.element(find.byType(MainLayout));
    final harness = CaptureHarness._(
      tester: tester,
      context: ctx,
      db: Provider.of<AppDatabase>(ctx, listen: false),
      groupRepository: Provider.of<GroupChatRepository>(ctx, listen: false),
      storage: Provider.of<StorageService>(ctx, listen: false),
      backend: backend,
      dir: await _resolveDir(captureDir),
      sandbox: sandbox,
      previousOnError: previousOnError,
    );
    boot.harness = harness;
    addTearDown(harness.close);
    await harness._startManifest();
    debugPrint('[capture] writing PNGs to ${harness.dir.path}');
    return harness;
  }

  /// Pump until [finder] mounts, or fail with the reason.
  Future<void> waitFor(
    Finder finder, {
    Duration timeout = const Duration(minutes: 2),
  }) => pumpUntilFound(tester, finder, timeout: timeout);

  /// Pump until [finder] is gone (use before tapping behind a closing dialog).
  Future<void> waitGone(
    Finder finder, {
    Duration timeout = const Duration(minutes: 2),
  }) => pumpUntilGone(tester, finder, timeout: timeout);

  /// Pump for [duration] - for animations with no findable end state.
  Future<void> settle([Duration duration = const Duration(seconds: 1)]) =>
      tester.pump(duration);

  /// Scroll [target] into view and let the frame settle. A target that is not
  /// inside a scrollable is left where it is.
  Future<void> frame(Finder target) async {
    if (target.evaluate().isEmpty) {
      fail('frame: $target is not mounted.');
    }
    try {
      await tester.ensureVisible(target.first);
      await tester.pump(const Duration(milliseconds: 400));
    } on StateError {
      // Not inside a scrollable.
      await tester.pump();
    }
  }

  /// Drag [dragFrom] until [target] mounts. Lists and sidebar sections build
  /// lazily, so "not in the tree yet" is the normal state before a capture;
  /// a plain ensureVisible cannot reach a widget that was never built.
  Future<void> scrollUntilMounted(
    Finder target, {
    required Finder dragFrom,
    Offset step = const Offset(0, -400),
    int maxSteps = 12,
    Duration between = const Duration(milliseconds: 300),
  }) async {
    for (var i = 0; i < maxSteps && target.evaluate().isEmpty; i++) {
      if (dragFrom.evaluate().isEmpty) {
        fail('scrollUntilMounted: dragFrom $dragFrom is not mounted.');
      }
      await tester.drag(dragFrom.first, step);
      await tester.pump(between);
    }
    if (target.evaluate().isEmpty) {
      fail('scrollUntilMounted: $target never mounted after $maxSteps drags.');
    }
    await tester.pump();
  }

  /// Write the window, or [of]'s rectangle plus [padding], to `<name>.png`
  /// and append it to captures.md. Returns the file it wrote.
  ///
  /// [pixelRatio] 1.0 matches the logical window (PR-sized); 2.0 is retina.
  /// The rect is clamped to the window, and an empty result fails loudly
  /// rather than writing a blank PNG.
  Future<File> shot(
    String name, {
    Finder? of,
    EdgeInsets padding = EdgeInsets.zero,
    double pixelRatio = 1.0,
    String? caption,
  }) async {
    final view = RendererBinding.instance.renderViews.first;
    final window = Offset.zero & view.size;
    var rect = window;
    if (of != null) {
      if (of.evaluate().isEmpty) {
        fail('Cannot capture "$name": $of is not mounted.');
      }
      final target = tester.getRect(of.first);
      rect = Rect.fromLTRB(
        target.left - padding.left,
        target.top - padding.top,
        target.right + padding.right,
        target.bottom + padding.bottom,
      ).intersect(window);
      if (rect.isEmpty) {
        fail(
          'Cannot capture "$name": $of maps to $target, outside the '
          '${view.size.width}x${view.size.height} window.',
        );
      }
    }

    await tester.pump();
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(rect, pixelRatio: pixelRatio);
    final width = image.width;
    final height = image.height;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
    final file = File(p.join(dir.path, '$safe.png'));
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    await File(p.join(dir.path, 'captures.md')).writeAsString(
      '\n## $safe\n\n![$safe]($safe.png)\n${caption == null ? '' : '\n$caption\n'}',
      mode: FileMode.append,
    );
    _shots.add(file);
    debugPrint('[capture] $safe: ${file.path} (${width}x$height)');
    return file;
  }

  /// Restore the error handler, stop the fake backend and drop the sandbox.
  /// Registered as a teardown by [boot]; safe to call twice.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    FlutterError.onError = _previousOnError;
    try {
      await backend.close();
    } catch (e) {
      debugPrint('[capture] backend close failed: $e');
    }
    try {
      _sandbox.deleteSync(recursive: true);
    } catch (e) {
      // The app's open DB/files can keep the directory locked on Windows;
      // the OS temp cleaner owns it from here.
      debugPrint('[capture] sandbox cleanup skipped: $e');
    }
  }

  /// Starts a fresh captures.md, first removing the PNGs the previous run
  /// recorded in it. Only those files are removed, so anything else in the
  /// output directory (other images included) is left alone.
  Future<void> _startManifest() async {
    final manifest = File(p.join(dir.path, 'captures.md'));
    if (manifest.existsSync()) {
      final recorded = RegExp(
        r'^!\[[^\]]*\]\(([^/\()]+\.png)\)\s*$',
        multiLine: true,
      );
      for (final m in recorded.allMatches(manifest.readAsStringSync())) {
        final name = m.group(1)!;
        if (name == '.' || name == '..') continue;
        final stale = File(p.join(dir.path, name));
        try {
          if (stale.existsSync()) stale.deleteSync();
        } catch (e) {
          debugPrint('[capture] could not remove stale $name: $e');
        }
      }
    }
    final view = RendererBinding.instance.renderViews.first;
    await File(p.join(dir.path, 'captures.md')).writeAsString(
      '# Screen captures\n\n'
      '- Run: ${DateTime.now().toIso8601String()}\n'
      '- Window: ${view.size.width.round()}x${view.size.height.round()}\n',
    );
  }

  static Future<Directory> _resolveDir(String? explicit) async {
    final env = Platform.environment['FPAI_CAPTURE_DIR'];
    final raw = explicit ?? ((env == null || env.trim().isEmpty) ? null : env);
    final dir = raw == null
        ? Directory(p.join(await _projectRoot(), 'build', 'fpai_captures'))
        : Directory(raw);
    dir.createSync(recursive: true);
    return dir;
  }

  /// The checkout root, found from the package location rather than the
  /// working directory, so the default output does not depend on where the
  /// test process happens to start. Falls back to walking up from the working
  /// directory to the folder holding pubspec.yaml.
  static Future<String> _projectRoot() async {
    try {
      final lib = await Isolate.resolvePackageUri(
        Uri.parse('package:front_porch_ai/'),
      );
      if (lib != null && lib.scheme == 'file') {
        final root = Directory(p.dirname(p.normalize(lib.toFilePath())));
        if (File(p.join(root.path, 'pubspec.yaml')).existsSync()) {
          return root.path;
        }
      }
    } on UnsupportedError {
      // Package resolution unavailable; fall through.
    }
    var d = Directory.current.absolute;
    while (true) {
      if (File(p.join(d.path, 'pubspec.yaml')).existsSync()) return d.path;
      final parent = d.parent;
      if (parent.path == d.path) break;
      d = parent;
    }
    fail(
      'Could not find the project root for the default capture directory. '
      'Pass captureDir: or set FPAI_CAPTURE_DIR.',
    );
  }

  static Future<void> _refusePort5001() async {
    try {
      final probe = await Socket.connect(
        InternetAddress.loopbackIPv4,
        5001,
        timeout: const Duration(milliseconds: 500),
      );
      probe.destroy();
      fail(
        'Something is listening on 127.0.0.1:5001 (a real KoboldCpp?). '
        'The app under test could treat it as a zombie. Close it first, or '
        'pass guardPort: false if you are certain it is safe.',
      );
    } on SocketException {
      // Nothing there - safe.
    }
  }
}

/// What [CaptureHarness.boot] has created so far. Its teardown cleans these up
/// if boot fails before it hands a finished harness to the test; after that,
/// the harness's own [CaptureHarness.close] teardown does it.
class _BootResources {
  _BootResources(this.sandbox);

  final Directory sandbox;
  FakeBackendServer? backend;
  FlutterExceptionHandler? previousOnError;
  bool errorHandlerReplaced = false;
  CaptureHarness? harness;

  Future<void> cleanUpIfUnfinished() async {
    if (harness != null) return;
    if (errorHandlerReplaced) FlutterError.onError = previousOnError;
    try {
      await backend?.close();
    } catch (e) {
      debugPrint('[capture] backend close failed: $e');
    }
    try {
      sandbox.deleteSync(recursive: true);
    } catch (e) {
      debugPrint('[capture] sandbox cleanup skipped: $e');
    }
  }
}
