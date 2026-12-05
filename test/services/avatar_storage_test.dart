// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';

void setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          final tmp = Directory.systemTemp.createTempSync('fpai_storage_');
          return tmp.path;
        }
        return null;
      });
}

Future<StorageService> createStorageService([
  Map<String, Object> initialValues = const {},
]) async {
  SharedPreferences.setMockInitialValues(initialValues);
  final service = StorageService();
  await service.initialized;
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  group('StorageService — characterAvatarDir', () {
    test('the name is sanitised into the avatars folder, spaces becoming underscores', () async {
      final svc = await createStorageService();

      final plain = svc.characterAvatarDir('Carly');
      expect(plain.path.contains('Carly'), isTrue);
      expect(plain.path.contains('avatars'), isTrue);

      // Characters a filename cannot hold are dropped.
      final dirty = svc.characterAvatarDir('Carly @#\$%');
      expect(dirty.path.contains('@'), isFalse);
      expect(dirty.path.contains('#'), isFalse);
      expect(dirty.path.contains('%'), isFalse);

      // Spaces become underscores; a hyphen survives.
      expect(svc.characterAvatarDir('Maggie the Cat').path.contains('Maggie_the_Cat'), isTrue);
      expect(svc.characterAvatarDir('Dark-Signer Carly').path.contains('Dark-Signer'), isTrue);

      // An empty name still resolves inside avatars.
      expect(svc.characterAvatarDir('').path.contains('avatars'), isTrue);
    });
  });

  group('StorageService — resolveCharacterImage', () {
    test('a basename and a subdirectory both resolve, and an absolute path is left alone', () async {
      final svc = await createStorageService();
      expect(svc.resolveCharacterImage('Carly.png').path.contains('Carly.png'), isTrue);
      expect(svc.resolveCharacterImage('/absolute/path/to/image.png').path, '/absolute/path/to/image.png');
      expect(svc.resolveCharacterImage('Carly/avatars/avatar_1.png').path.contains('Carly/avatars/avatar_1.png'), isTrue);
    });
  });

  group('StorageService — charactersDir', () {
    test('points at the KoboldManager characters folder', () async {
      final svc = await createStorageService();
      expect(svc.charactersDir.path.contains('KoboldManager'), isTrue);
      expect(svc.charactersDir.path.contains('Characters'), isTrue);
    });
  });
}