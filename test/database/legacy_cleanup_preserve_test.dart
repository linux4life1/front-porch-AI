// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/data_migration_service.dart';

class _FakeDocsDir extends PathProviderPlatform {
  _FakeDocsDir(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late File kept;
  late File doomed;
  late File world;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('fpai_legacy_cleanup_');
    PathProviderPlatform.instance = _FakeDocsDir(root.path);

    final chatDir = Directory('${root.path}/chats/Nina_123')..createSync(recursive: true);
    kept = File('${chatDir.path}/1700000000.json')..writeAsStringSync('{"m":1}');
    doomed = File('${chatDir.path}/1700000001.json')..writeAsStringSync('{"messages":[]}');

    final worldsDir = Directory('${root.path}/worlds')..createSync(recursive: true);
    world = File('${worldsDir.path}/Ashford.json')..writeAsStringSync('{}');
  });

  tearDown(() {
    try {
      root.deleteSync(recursive: true);
    } catch (_) {
      /* no-op */
    }
  });

  test('a preserved file survives cleanup while its siblings are deleted', () async {
    SharedPreferences.setMockInitialValues({});

    await DataMigrationService.cleanupLegacyFiles(preserve: {kept.path});

    expect(kept.existsSync(), isTrue, reason: 'the only copy of an un-imported chat must stay on disk');
    expect(doomed.existsSync(), isFalse);
    expect(world.existsSync(), isFalse);
    expect(Directory('${root.path}/chats/Nina_123').existsSync(), isTrue);
  });

  test('the every-launch call with no arguments honours the persisted list', () async {
    SharedPreferences.setMockInitialValues({
      'db_migration_unimported_files': [kept.path],
    });

    await DataMigrationService.cleanupLegacyFiles();

    expect(kept.existsSync(), isTrue);
    expect(doomed.existsSync(), isFalse);
  });
}
