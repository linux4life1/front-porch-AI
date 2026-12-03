// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_admin_swap.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:path/path.dart' as p;

import '../kobold_service_test.dart' show createStorageService, setupPathProviderMock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  late StorageService storage;
  late KoboldService kobold;
  late Directory dir;
  late String engine;
  late String model;

  setUp(() async {
    storage = await createStorageService();
    kobold = KoboldService(storage);
    dir = Directory.systemTemp.createTempSync('fpai_old_engine_');
    engine = p.join(dir.path, 'koboldcpp');
    model = p.join(dir.path, 'model.gguf');
    File(model).writeAsBytesSync([...'GGUF'.codeUnits, 3, 0, 0, 0]);
  });

  tearDown(() {
    kobold.dispose();
    final admin = koboldAdminDirFor(storage);
    if (FileSystemEntity.isFileSync(admin)) File(admin).deleteSync();
    dir.deleteSync(recursive: true);
  });

  test('an engine older than 1.112 is not started, and the reason says to '
      'update it', () async {
    File(engine).writeAsBytesSync([0]);
    await KoboldBinaryVersion.write(dir.path, version: '1.110', size: 1);

    final result = await kobold.launch(engine, pickedModel: model, port: 5998);

    expect(result.started, isFalse);
    expect(result.message, contains('too old'));
    expect(result.message, contains('1.112'));
    expect(kobold.isRunning, isFalse);
  });

  void expectReachedTheSpawn(KoboldLaunchResult result) {
    expect(result.started, isFalse);
    expect(result.message, contains('could not be started'));
    expect(result.message, isNot(contains('too old')));
  }

  test('1.112 goes on to start', () async {
    await KoboldBinaryVersion.write(dir.path, version: '1.112', size: 1);
    expectReachedTheSpawn(await kobold.launch(engine, pickedModel: model, port: 5998));
  });

  test('an engine of unknown version goes on to start', () async {
    expectReachedTheSpawn(await kobold.launch(engine, pickedModel: model, port: 5998));
  });
}
