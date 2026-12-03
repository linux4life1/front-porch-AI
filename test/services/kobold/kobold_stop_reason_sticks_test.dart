// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:path/path.dart' as p;

import '../kobold_service_test.dart' show createStorageService, setupPathProviderMock;

Future<void> _until(bool Function() done, {int tries = 300}) async {
  for (var i = 0; i < tries && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  late StorageService storage;
  late KoboldService kobold;
  late Directory dir;
  late String model;
  late HttpServer stranger;

  var asked = 0;

  late bool Function() answerWhen;

  setUp(() async {
    HttpOverrides.global = null;
    storage = await createStorageService();
    kobold = KoboldService(storage);
    dir = Directory.systemTemp.createTempSync('fpai_reason_sticks_');
    model = p.join(dir.path, 'model.gguf');
    File(model).writeAsBytesSync([...'GGUF'.codeUnits, 3, 0, 0, 0]);
    asked = 0;
    answerWhen = () => true;
    stranger = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    stranger.listen((request) async {
      if (request.uri.path == '/api/extra/version') asked++;
      await _until(answerWhen, tries: 500);
      request.response
        ..statusCode = answerWhen() ? 200 : 503
        ..write('{"result":"KoboldCpp","version":"1.122.1"}');
      await request.response.close();
    });
    kobold.setBaseUrl('http://127.0.0.1:${stranger.port}');
  });

  tearDown(() async {
    await kobold.stopKobold();
    kobold.dispose();
    await stranger.close(force: true);
    final left = await Process.run('pgrep', ['-f', RegExp.escape(dir.path)]);
    dir.deleteSync(recursive: true);
    expect((left.stdout as String).trim(), isEmpty, reason: 'no engine is left running after the test');
  });

  final skipOnWindows = Platform.isWindows ? 'the engine here is a shell script' : false;

  String dyingAfter(String seconds) {
    final script = p.join(dir.path, 'koboldcpp-dies');
    File(script).writeAsStringSync(
      '#!/bin/sh\n'
      'sleep $seconds\n'
      "echo 'ggml_backend_cuda_buffer_type_alloc_buffer: allocating 9000.00 "
      "MiB on device 0: cudaMalloc failed: out of memory'\n"
      'sleep 0.3\n'
      'exit 1\n',
    );
    Process.runSync('chmod', ['755', script]);
    return script;
  }

  Future<void> expectReasonKept(Stopwatch since) async {
    await _until(() => since.elapsed > const Duration(milliseconds: 6800), tries: 600);
    printOnFailure('version requests: $asked\nlogs:\n${kobold.logs.join('\n')}');
    expect(kobold.lastFailure, isNotNull);
    expect(kobold.modelLoadingStatus, kobold.lastFailure!.message);
    expect(kobold.modelLoadingStatus, contains('ran out of graphics memory'));
    expect(kobold.phase, KoboldPhase.stopped);
  }

  test('an engine that exits before it is ready: something answering on its '
      'port at the next poll does not wipe why it stopped', () async {
    answerWhen = () => kobold.lastFailure != null;
    final since = Stopwatch()..start();
    final started = await kobold.startKobold(dyingAfter('0'), model, port: stranger.port);
    expect(started.started, isTrue, reason: 'it was spawned');
    await _until(() => kobold.lastFailure != null);
    expect(kobold.isRunning, isFalse, reason: 'it stopped on its own');

    await expectReasonKept(since);
  }, skip: skipOnWindows);

  test('an engine that exits while the poll waits for an answer: the late '
      'answer does not wipe why it stopped', () async {
    answerWhen = () => kobold.lastFailure != null;
    final since = Stopwatch()..start();
    final started = await kobold.startKobold(dyingAfter('5.4'), model, port: stranger.port);
    expect(started.started, isTrue, reason: 'it was spawned');
    await _until(() => kobold.lastFailure != null, tries: 450);
    expect(kobold.isRunning, isFalse, reason: 'it stopped on its own');
    expect(asked, greaterThan(0), reason: 'the poll asked while it ran');

    await expectReasonKept(since);
  }, skip: skipOnWindows);
}
