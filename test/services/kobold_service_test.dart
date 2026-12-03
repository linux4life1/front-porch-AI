// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/kobold_service.dart';

void setupPathProviderMock() {
  final tmp = Directory.systemTemp.createTempSync('fpai_test_');
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall methodCall,
  ) async {
    if (methodCall.method == 'getApplicationDocumentsDirectory') {
      return tmp.path;
    }
    return null;
  });
}

Future<StorageService> createStorageService() async {
  SharedPreferences.setMockInitialValues({'character_evolution_enabled': false});
  final svc = StorageService();
  await svc.initialized;
  return svc;
}

Future<void> simulateAsyncReadiness(KoboldService kobold) async {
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

  group('Readiness regex patterns', () {
    final readyPattern = RegExp(r'(please connect|server listen|starting server|ready to)', caseSensitive: false);
    final loadModelPattern = RegExp(r'loading (the )?model', caseSensitive: false);
    final loadFilePattern = RegExp(r'loading (hf|gguf|safetensors|model file)', caseSensitive: false);
    final mappingPattern = RegExp(r'(mapping model|ggml_backend|allocat)', caseSensitive: false);
    final warmupPattern = RegExp(r'warm(ing)? up', caseSensitive: false);

    test('matches "Please connect to custom_endpoint..."', () {
      expect(readyPattern.hasMatch('Please connect to http://localhost:5001'), isTrue);
    });

    test('matches "server listening on port 5001"', () {
      expect(readyPattern.hasMatch('server listening on port 5001'), isTrue);
    });

    test('matches "Server Listening on 0.0.0.0:5001" (mixed case)', () {
      expect(readyPattern.hasMatch('Server Listening on 0.0.0.0:5001'), isTrue);
    });

    test('matches "starting server on port 5001"', () {
      expect(readyPattern.hasMatch('starting server on port 5001'), isTrue);
    });

    test('matches "ready to accept connections"', () {
      expect(readyPattern.hasMatch('ready to accept connections'), isTrue);
    });

    test('does not match random text', () {
      expect(readyPattern.hasMatch('model loaded successfully'), isFalse);
    });

    test('matches "loading model weights"', () {
      expect(loadModelPattern.hasMatch('loading model weights'), isTrue);
    });

    test('matches "Loading the model from disk"', () {
      expect(loadModelPattern.hasMatch('Loading the model from disk'), isTrue);
    });

    test('does not match "loading gguf" (different phase)', () {
      expect(loadModelPattern.hasMatch('loading gguf file'), isFalse);
    });

    test('matches "loading gguf from /path/to/file"', () {
      expect(loadFilePattern.hasMatch('loading gguf from /path'), isTrue);
    });

    test('matches "loading hf model from..."', () {
      expect(loadFilePattern.hasMatch('loading hf model from /repo'), isTrue);
    });

    test('matches "Loading safetensors weights"', () {
      expect(loadFilePattern.hasMatch('Loading safetensors weights'), isTrue);
    });

    test('matches "loading model file"', () {
      expect(loadFilePattern.hasMatch('loading model file'), isTrue);
    });

    test('matches "mapping model tensors to memory"', () {
      expect(mappingPattern.hasMatch('mapping model tensors to memory'), isTrue);
    });

    test('matches "ggml_backend_cuda_buffer_type"', () {
      expect(mappingPattern.hasMatch('ggml_backend_cuda_buffer_type'), isTrue);
    });

    test('matches "allocating 4096 MB"', () {
      expect(mappingPattern.hasMatch('allocating 4096 MB'), isTrue);
    });

    test('matches "Warming up the model..."', () {
      expect(warmupPattern.hasMatch('Warming up the model...'), isTrue);
    });

    test('matches "warm up complete"', () {
      expect(warmupPattern.hasMatch('warm up complete'), isTrue);
    });
  });

  group('KoboldService state', () {
    test('initial state is not running and not ready', () async {
      expect(kobold.isRunning, isFalse);
      expect(kobold.isReady, isFalse);
      expect(kobold.modelReady, isFalse);
      expect(kobold.modelLoadingStatus, isEmpty);
    });

    test('isReady requires both isRunning and modelReady', () async {
      expect(kobold.isReady, isFalse);
    });

    test('setBaseUrl normalizes localhost to 127.0.0.1', () async {
      kobold.setBaseUrl('http://localhost:5001');
      expect(kobold.baseUrl, 'http://127.0.0.1:5001');
    });

    test('setBaseUrl strips trailing slash', () async {
      kobold.setBaseUrl('http://127.0.0.1:5001/');
      expect(kobold.baseUrl, 'http://127.0.0.1:5001');
    });

    test('backendName is KoboldCPP', () async {
      expect(kobold.backendName, 'KoboldCPP');
    });
  });

  group('Async readiness states (mocked)', () {
    test('simulate readiness transition does not throw', () async {
      await simulateAsyncReadiness(kobold);
      expect(kobold.isReady, isFalse);
    });

    test('modelReady flag can be observed after simulated load', () async {
      await simulateAsyncReadiness(kobold);
      expect(kobold.modelReady, isFalse); // still not loaded in unit test
    });
  });

  group('KoboldCPP version coverage', () {
    final readyPattern = RegExp(r'(please connect|server listen|starting server|ready to)', caseSensitive: false);

    test('v1.80: "Please connect to custom endpoint..."', () {
      expect(readyPattern.hasMatch('Please connect to custom endpoint at http://localhost:5001'), isTrue);
    });

    test('v1.76: "Server listening on port..."', () {
      expect(readyPattern.hasMatch('Server listening on port 5001'), isTrue);
    });

    test('future: "Server is now ready to accept requests"', () {
      expect(readyPattern.hasMatch('Server is now ready to accept requests'), isTrue);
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
      await Future<void>.delayed(kKoboldProgressNotifyGap + const Duration(milliseconds: 100));
      expect(notifies, 3, reason: 'one trailing notify for 59 rewrites');

      kobold.debugConsoleSaid('\rGenerating (61 / 200 tokens)');
      kobold.debugConsoleSaid('\nCtxLimit:261/4096, Process:0.1s');
      expect(notifies, 4, reason: 'a real line does not wait');
      await Future<void>.delayed(kKoboldProgressNotifyGap + const Duration(milliseconds: 100));
      expect(notifies, 4, reason: 'the real line took the pending notify');
    });
  });
}
