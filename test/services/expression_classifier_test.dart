// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for ExpressionClassifierService, LLMExpressionClassifier, and
// OnnxDownloadProgress. Validates the ONNX classification routing, download
// progress tracking, and emotion result parsing.

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/expression_classifier.dart';

/// Mock the path_provider plugin so StorageService._init() can resolve
/// getApplicationDocumentsDirectory() without a real platform channel.
void setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          final tmp = Directory.systemTemp.createTempSync('fpai_expr_test_');
          return tmp.path;
        }
        return null;
      });
}

/// Helper: create a StorageService backed by in-memory SharedPreferences.
Future<StorageService> createStorageService({
  Map<String, Object> initialValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialValues);
  final service = StorageService();
  await service.initialized;
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  group('OnnxDownloadProgress', () {
    test('the fraction tracks the bytes, and a zero total reads as 0.0', () {
      expect(
        OnnxDownloadProgress(
          file: 'model.onnx', downloaded: 3000000, total: 10000000,
        ).fraction, closeTo(0.3, 0.001),
      );
      // A total of zero would divide by zero, so it reads as nothing done.
      expect(
        OnnxDownloadProgress(
          file: 'model.onnx', downloaded: 500, total: 0,
        ).fraction, equals(0.0),
      );
      expect(
        OnnxDownloadProgress(
          file: 'model.onnx', downloaded: 10000000, total: 10000000,
        ).fraction, equals(1.0),
      );
      expect(
        OnnxDownloadProgress(
          file: 'model.onnx', downloaded: 100, total: 200,
        ).file, equals('model.onnx'),
      );
    });
  });

  group('EmotionResult', () {
    test('fromJson reads the winners, the top three, and every default', () {
      final json = {
        'emotion': 'joy', 'confidence': 0.92, 'top_3': [
          {'emotion': 'joy', 'confidence': 0.92}, {'emotion': 'excitement', 'confidence': 0.05}, {'emotion': 'amusement', 'confidence': 0.03},
        ],
      };
      final result = EmotionResult.fromJson(json);
      expect(result.emotion, equals('joy'));
      expect(result.confidence, equals(0.92));
      expect(result.topCandidates.length, equals(3));
      expect(result.topCandidates[0].emotion, equals('joy'));
      expect(result.topCandidates[0].confidence, equals(0.92));

      // A missing top_3 leaves the list empty.
      final noTop = EmotionResult.fromJson({
        'emotion': 'sadness', 'confidence': 0.85,
      });
      expect(noTop.emotion, equals('sadness'));
      expect(noTop.confidence, equals(0.85));
      expect(noTop.topCandidates, isEmpty);

      // An empty object takes every default.
      final bare = EmotionResult.fromJson(<String, dynamic>{});
      expect(bare.emotion, equals('neutral'));
      expect(bare.confidence, equals(0.0));
      expect(bare.topCandidates, isEmpty);

      // A candidate with no confidence reads as 0.0, and the constructor carries both fields.
      expect(
        EmotionResult.fromJson({
          'emotion': 'joy', 'confidence': 0.9, 'top_3': [
            {'emotion': 'joy'},
          ],
        }).topCandidates[0].confidence, equals(0.0),
      );
      const candidate = EmotionCandidate(emotion: 'joy', confidence: 0.95);
      expect(candidate.emotion, equals('joy'));
      expect(candidate.confidence, equals(0.95));
    });
  });

  group('LLMExpressionClassifier', () {
    test('the label ladder decides, and an unmapped one is reclassified', () async {
      // An empty current emotion is already neutral.
      final empty = LLMExpressionClassifier(
        getCurrentEmotion: () => '', reclassify: (e) async => 'neutral',
      );
      final emptyResult = await empty.classify('test');
      expect(emptyResult.emotion, equals('neutral'));
      expect(emptyResult.confidence, equals(1.0));

      // A standard label matches directly at full confidence.
      final direct = LLMExpressionClassifier(
        getCurrentEmotion: () => 'joy', reclassify: (e) async => 'joy',
      );
      final directResult = await direct.classify('test');
      expect(directResult.emotion, equals('joy'));
      expect(directResult.confidence, equals(1.0));

      // A nuanced emotion maps to its standard label at reduced confidence.
      final nuanced = LLMExpressionClassifier(
        getCurrentEmotion: () => 'elated', reclassify: (e) async => 'joy',
      );
      final nuancedResult = await nuanced.classify('test');
      expect(nuancedResult.emotion, equals('joy'));
      expect(nuancedResult.confidence, equals(0.9));
    });

    test(
      'an unmapped emotion is reclassified, and every failure lands on neutral', () async {
        var reclassifyCalled = false;
        final mapped = LLMExpressionClassifier(
          getCurrentEmotion: () => 'blorp', reclassify: (e) async {
            reclassifyCalled = true;
            return 'fear';
          },
        );
        final mappedResult = await mapped.classify('test');
        expect(reclassifyCalled, isTrue);
        expect(mappedResult.emotion, equals('fear'));
        expect(mappedResult.confidence, equals(0.8));

        // A reclassify that throws still resolves, at half confidence.
        final throwing = LLMExpressionClassifier(
          getCurrentEmotion: () => 'blorp', reclassify: (e) async => throw Exception('LLM error'),
        );
        final thrownResult = await throwing.classify('test');
        expect(thrownResult.emotion, equals('neutral'));
        expect(thrownResult.confidence, equals(0.5));

        // A reclassify that answers with something unrecognisable also lands on neutral.
        final invalid = LLMExpressionClassifier(
          getCurrentEmotion: () => 'blorp', reclassify: (e) async => 'not_a_valid_label',
        );
        final invalidResult = await invalid.classify('test');
        expect(invalidResult.emotion, equals('neutral'));
        expect(invalidResult.confidence, equals(0.8));

        // Availability does not depend on the backend.
        expect(
          await LLMExpressionClassifier(
            getCurrentEmotion: () => '', reclassify: (e) async => 'neutral',
          ).isAvailable(), isTrue,
        );
      },
    );
  });

  group('ExpressionClassifierService', () {
    test(
      'the mode decides whether classify answers, and switching takes effect', () async {
        // Default is llm mode.
        final storage = await createStorageService();
        final service = ExpressionClassifierService(storage);
        await service.ensureInitialized(
          getCurrentEmotion: () => 'joy', reclassify: (e) async => 'joy',
        );
        expect(service.activeMode, equals('llm'));

        final llmResult = await service.classify('I feel great!');
        expect(llmResult, isNotNull);
        expect(llmResult!.emotion, equals('joy'));

        // Before anything is initialised, nothing is downloading or ready.
        final fresh = ExpressionClassifierService(await createStorageService());
        expect(fresh.isDownloading, isFalse);
        expect(fresh.modelReady, isFalse);
        expect(fresh.downloadProgress, isNull);

        // Initialising notifies listeners.
        var listenerCalled = false;
        final notifying = ExpressionClassifierService(
          await createStorageService(),
        );
        notifying.addListener(() => listenerCalled = true);
        await notifying.ensureInitialized(
          getCurrentEmotion: () => 'joy', reclassify: (e) async => 'joy',
        );
        expect(listenerCalled, isTrue);

        // Switching to manual stops classify answering.
        await storage.expressionSettings.setExpressionClassificationMode(
          'manual',
        );
        await service.ensureInitialized(
          getCurrentEmotion: () => 'joy', reclassify: (e) async => 'joy',
        );
        expect(service.activeMode, equals('manual'));
        expect(await service.classify('test text'), isNull);

        // A service created while already in manual mode never initialises a classifier.
        final manualStorage = await createStorageService();
        await manualStorage.expressionSettings.setExpressionClassificationMode(
          'manual',
        );
        final manualService = ExpressionClassifierService(manualStorage);
        await manualService.ensureInitialized(
          getCurrentEmotion: () => 'joy', reclassify: (e) async => 'joy',
        );
        expect(manualService.activeMode, equals('manual'));
      },
    );
  });
}
