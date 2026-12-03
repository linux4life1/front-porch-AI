// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/backend_facade.dart';

import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_services.dart';
import '../../golden/support/fakes_storage.dart';

class _Storage extends FakeStorageService {
  _Storage(this._bin);
  final Directory _bin;

  @override
  Directory get binDir => _bin;
}

class _Kobold extends FakeKoboldService {
  @override
  bool get isProcessRunning => true;
}

class _Llm extends FakeLLMProvider {
  final kobold = _Kobold();

  final loaded = Completer<void>();
  int reloads = 0;
  bool fails = false;

  @override
  KoboldService get koboldService => kobold;

  @override
  Future<KoboldLaunchResult?> reloadChatKobold() async {
    reloads++;
    if (fails) throw StateError('KoboldCpp did not answer');
    await loaded.future;
    return null;
  }
}

void main() {
  late Directory dir;
  late _Storage storage;
  late _Llm llm;
  late BackendFacade facade;
  late String preset;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fpai chat preset');
    preset = p.join(dir.path, 'Long chats.kcpps');
    File(preset).writeAsStringSync(jsonEncode({'contextsize': 32768}));
    storage = _Storage(dir);
    llm = _Llm();
    facade = BackendFacade(llm, storage, FakeModelManager());
  });

  tearDown(() {
    if (!llm.loaded.isCompleted) llm.loaded.complete();
    dir.deleteSync(recursive: true);
  });

  test('the pick is answered while the model is still loading', () async {
    final answered = facade.setChatPreset(preset);

    expect(
      await answered.timeout(const Duration(seconds: 2)),
      isTrue,
      reason: 'held for the whole load, the request would sit here',
    );
    expect(storage.backendSettings.activeKcppsPath, preset);
    expect(llm.reloads, 1, reason: 'the reload was asked for');
    expect(llm.loaded.isCompleted, isFalse, reason: 'and is still going');
  });

  test('a reload that fails does not turn the stored pick into an error', () async {
    llm.fails = true;

    expect(await facade.setChatPreset(preset), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(storage.backendSettings.activeKcppsPath, preset);
    expect(llm.reloads, 1);
  });
}
