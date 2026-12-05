// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/kobold_service.dart';

/// Mock the path_provider plugin so StorageService._init() can resolve
/// getApplicationDocumentsDirectory() without a real platform channel.
/// Uses a single persistent temp directory for test stability.
void setupPathProviderMock() {
  final tmp = Directory.systemTemp.createTempSync('fpai_test_');
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          return tmp.path;
        }
        return null;
      });
}

/// Create a real StorageService backed by in-memory SharedPreferences.
Future<StorageService> createStorageService() async {
  SharedPreferences.setMockInitialValues({
    // Disable periodic persona/evolution in kobold tests to avoid any cross-talk
    // with chat service periodic thins when chat is exercised indirectly.
    'character_evolution_enabled': false,
  });
  final svc = StorageService();
  await svc.initialized;
  return svc;
}

/// Helper to simulate async readiness state transitions for testing.
/// Allows tests to await readiness without real process/http dependencies.
Future<void> simulateAsyncReadiness(KoboldService kobold) async {
  // In real code this is driven by log parsing + readiness probe.
  // For tests we directly exercise the observable state machine.
  // This helper documents the expected async flow.
  await Future.delayed(const Duration(milliseconds: 10));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  late StorageService storage;
  late KoboldService kobold;

  setUp(() async {
    storage = await createStorageService();
    kobold = KoboldService(storage);
  });

  tearDown(() {
    kobold.dispose();
  });

  // The readiness patterns are private static fields on KoboldService, and
  // _parseLoadingStatus is a void method on a private field, so the compiled
  // patterns are what get exercised here. They guard against wording changes
  // across KoboldCPP versions.
  group('Readiness regex patterns', () {
    final readyPattern = RegExp(
      r'(please connect|server listen|starting server|ready to)', caseSensitive: false,
    );
    final loadModelPattern = RegExp(
      r'loading (the )?model', caseSensitive: false,
    );
    final loadFilePattern = RegExp(
      r'loading (hf|gguf|safetensors|model file)', caseSensitive: false,
    );
    final mappingPattern = RegExp(
      r'(mapping model|ggml_backend|allocat)', caseSensitive: false,
    );
    final warmupPattern = RegExp(r'warm(ing)? up', caseSensitive: false);

    test(
      'each phase pattern matches the wording KoboldCPP emits and refuses the rest', () {
        // ready
        expect(
          readyPattern.hasMatch('Please connect to http://localhost:5001'),
          isTrue,
        );
        expect(readyPattern.hasMatch('server listening on port 5001'), isTrue);
        expect(
          readyPattern.hasMatch('Server Listening on 0.0.0.0:5001'), isTrue,
        ); // mixed case
        expect(readyPattern.hasMatch('starting server on port 5001'), isTrue);
        expect(readyPattern.hasMatch('ready to accept connections'), isTrue);
        expect(readyPattern.hasMatch('model loaded successfully'), isFalse);

        // loadModel is the weights phase, distinct from loading a file
        expect(loadModelPattern.hasMatch('loading model weights'), isTrue);
        expect(
          loadModelPattern.hasMatch('Loading the model from disk'), isTrue,
        );
        expect(loadModelPattern.hasMatch('loading gguf file'), isFalse);

        // loadFile
        expect(loadFilePattern.hasMatch('loading gguf from /path'), isTrue);
        expect(loadFilePattern.hasMatch('loading hf model from /repo'), isTrue);
        expect(loadFilePattern.hasMatch('Loading safetensors weights'), isTrue);
        expect(loadFilePattern.hasMatch('loading model file'), isTrue);

        // mapping
        expect(
          mappingPattern.hasMatch('mapping model tensors to memory'), isTrue,
        );
        expect(
          mappingPattern.hasMatch('ggml_backend_cuda_buffer_type'), isTrue,
        );
        expect(mappingPattern.hasMatch('allocating 4096 MB'), isTrue);

        // warmup
        expect(warmupPattern.hasMatch('Warming up the model...'), isTrue);
        expect(warmupPattern.hasMatch('warm up complete'), isTrue);
      },
    );
  });

  group('KoboldService state', () {
    test(
      'a fresh service is not running, and the base URL normalises', () async {
        expect(kobold.isRunning, isFalse);
        expect(kobold.isReady, isFalse);
        expect(kobold.modelReady, isFalse);
        expect(kobold.modelLoadingStatus, isEmpty);
        // isReady needs both isRunning and modelReady.
        expect(kobold.isReady, isFalse);

        kobold.setBaseUrl('http://localhost:5001');
        expect(kobold.baseUrl, 'http://127.0.0.1:5001');
        kobold.setBaseUrl('http://127.0.0.1:5001/');
        expect(kobold.baseUrl, 'http://127.0.0.1:5001');

        expect(kobold.backendName, 'KoboldCPP');
      },
    );
  });

  group('Async readiness states (mocked)', () {
    test(
      'a simulated readiness transition leaves the observable state alone', () async {
        await simulateAsyncReadiness(kobold);
        // Real logs and the probe drive these; a unit test cannot.
        expect(kobold.isReady, isFalse);
        expect(kobold.modelReady, isFalse);
      },
    );
  });

  group('KoboldCPP version coverage', () {
    final readyPattern = RegExp(
      r'(please connect|server listen|starting server|ready to)', caseSensitive: false,
    );

    test('the ready pattern covers every wording across versions', () {
      // v1.80+
      expect(
        readyPattern.hasMatch(
          'Please connect to custom endpoint at http://localhost:5001',
        ), isTrue,
      );
      // v1.76
      expect(readyPattern.hasMatch('Server listening on port 5001'), isTrue);
      // A hypothetical future wording the alternation still catches.
      expect(
        readyPattern.hasMatch('Server is now ready to accept requests'), isTrue,
      );
    });
  });

  group('Console notifies', () {
    test('progress rewrites coalesce; a new line notifies at once', () async {
      var notifies = 0;
      kobold.addListener(() => notifies++);

      kobold.debugConsoleSaid('Starting server on port 5001');
      expect(notifies, 1, reason: 'a new line notifies at once');
      kobold.debugConsoleSaid('Generating (1 / 200 tokens)');
      expect(notifies, 2, reason: 'the first progress line is a new line');

      for (var i = 2; i <= 60; i++) {
        kobold.debugConsoleSaid('\rGenerating ($i / 200 tokens)');
      }
      expect(notifies, 2, reason: 'rewrites wait for the trailing notify');
      expect(kobold.logs.last, 'Generating (60 / 200 tokens)');
      await Future<void>.delayed(
        kKoboldProgressNotifyGap + const Duration(milliseconds: 100),
      );
      expect(notifies, 3, reason: 'one trailing notify for 59 rewrites');

      kobold.debugConsoleSaid('\rGenerating (61 / 200 tokens)');
      kobold.debugConsoleSaid('\nCtxLimit:261/4096, Process:0.1s');
      expect(notifies, 4, reason: 'a real line does not wait');
      await Future<void>.delayed(
        kKoboldProgressNotifyGap + const Duration(milliseconds: 100),
      );
      expect(notifies, 4, reason: 'the real line took the pending notify');
    });
  });
}
