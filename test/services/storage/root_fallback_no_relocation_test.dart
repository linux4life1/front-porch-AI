// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// library with blank avatars, and no warning anywhere, because the

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/storage_service.dart';

late Directory _fakeDocs;

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall methodCall,
  ) async {
    if (methodCall.method == 'getApplicationDocumentsDirectory') {
      return _fakeDocs.path;
    }
    return null;
  });
}

Map<String, Object> _rootPrefs(String value) => {'root_path': value, 'beta_root_path': value, 'root_path_beta': value};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _fakeDocs = Directory.systemTemp.createTempSync('fpai_docs_');
    _setupPathProviderMock();
  });

  test('a subdirectory that cannot be created does not move the root', () async {
    final root = Directory.systemTemp.createTempSync('fpai_root_');
    File('${root.path}${Platform.pathSeparator}chats').writeAsStringSync('x');

    SharedPreferences.setMockInitialValues(_rootPrefs(root.path));
    final service = StorageService();
    addTearDown(service.dispose);

    await service.initialized.timeout(const Duration(seconds: 10));

    expect(service.rootPath, root.path);
    expect(service.binDir.path.startsWith(root.path), isTrue);
    expect(service.rootDirectoriesUnavailable, isTrue);
    expect(Directory('${root.path}/worlds').existsSync(), isTrue);
    expect(Directory('${root.path}/groups').existsSync(), isTrue);
  });

  test('a healthy root reports no directory problem', () async {
    final root = Directory.systemTemp.createTempSync('fpai_root_ok_');
    SharedPreferences.setMockInitialValues(_rootPrefs(root.path));
    final service = StorageService();
    addTearDown(service.dispose);

    await service.initialized.timeout(const Duration(seconds: 10));

    expect(service.rootPath, root.path);
    expect(service.rootDirectoriesUnavailable, isFalse);
    expect(Directory('${root.path}/chats').existsSync(), isTrue);
  });
}
