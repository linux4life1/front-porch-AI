// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';

class _LoopbackHttp extends HttpOverrides {}

void main() {
  final files = {
    'model.gguf': [1, 2, 3, 4],
    'steer.gguf': [7, 8, 9, 10],
  };
  final manifest = files.map((name, bytes) => MapEntry(name, (bytes: bytes.length, sha: sha256.convert(bytes).toString(), source: null)));

  late Directory directory;
  late HttpServer server;
  late Uri source;
  late List<String> requests;
  late List<ZonosModelStatus> states;
  late ZonosModelPack pack;
  late Future<void> Function(HttpRequest) respond;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zonos-model-status-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source = Uri(scheme: 'http', host: server.address.address, port: server.port, path: '/');
    requests = [];
    states = [];
    pack = ZonosModelPack(directory, assets: manifest, source: source, onChanged: () => states.add(pack.status));
    server.listen((request) async {
      requests.add(request.uri.path);
      await respond(request);
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  test(
    'inspection is local, callers join one download, and a reconnect sees verified readiness',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final started = Completer<void>();
      final release = Completer<void>();
      final chunkObserved = Completer<void>();
      pack = ZonosModelPack(
        directory,
        assets: manifest,
        source: source,
        onChanged: () {
          states.add(pack.status);
          if (pack.status.progress != null && !chunkObserved.isCompleted) chunkObserved.complete();
        },
      );
      respond = (request) async {
        final name = request.uri.pathSegments.single;
        final bytes = files[name]!;
        request.response
          ..bufferOutput = false
          ..contentLength = bytes.length;
        if (name == 'model.gguf') {
          request.response.add(bytes.take(2).toList());
          await request.response.flush();
          started.complete();
          await release.future;
          request.response.add(bytes.skip(2).toList());
        } else {
          request.response.add(bytes);
        }
        await request.response.close();
      };

      await pack.inspect();
      expect(pack.status.phase, ZonosModelPhase.missing);
      expect(requests, isEmpty);
      final desktop = pack.install(null);
      await started.future;
      await chunkObserved.future;
      await pack.inspect();
      expect(pack.status.phase, ZonosModelPhase.downloading);
      expect(pack.status.progress, closeTo(0.25, 0.001));
      final hosted = pack.install(null);
      expect(hosted, same(desktop));
      release.complete();
      expect(await Future.wait([desktop, hosted]), [true, true]);
      expect(requests, ['/model.gguf', '/steer.gguf']);
      expect(
        states.map((state) => state.phase),
        containsAllInOrder([ZonosModelPhase.missing, ZonosModelPhase.verifying, ZonosModelPhase.downloading, ZonosModelPhase.verifying, ZonosModelPhase.ready]),
      );
      final reopened = ZonosModelPack(directory, assets: manifest, source: source);
      await reopened.inspect();
      expect(reopened.status.phase, ZonosModelPhase.ready);
      expect(requests, hasLength(2));
    }, _LoopbackHttp()),
  );

  test(
    'failed integrity check stays out of Ready until a verified retry',
    () => HttpOverrides.runWithHttpOverrides(() async {
      var corrupt = true;
      respond = (request) async {
        final bytes = files[request.uri.pathSegments.single]!;
        request.response
          ..contentLength = bytes.length
          ..add(corrupt ? List.filled(bytes.length, 0) : bytes);
        await request.response.close();
      };

      expect(await pack.install(null), isFalse);
      expect(pack.status.phase, ZonosModelPhase.failed);
      expect(pack.status.error, contains('integrity check'));
      expect(states.map((state) => state.phase), isNot(contains(ZonosModelPhase.ready)));
      expect(await pack.directory.exists(), isFalse);
      corrupt = false;
      expect(await pack.install(null), isTrue);
      expect(pack.status.phase, ZonosModelPhase.ready);
      expect(pack.status.error, isNull);
      expect(requests, ['/model.gguf', '/model.gguf', '/steer.gguf']);
    }, _LoopbackHttp()),
  );

  test('reopening rechecks changed local files without fetching', () async {
    respond = (request) => request.response.close();
    await pack.directory.create();
    final core = File('${pack.directory.path}/model.gguf');
    final steering = File('${pack.directory.path}/steer.gguf');
    await core.writeAsBytes(files['model.gguf']!);
    await steering.writeAsBytes(files['steer.gguf']!);
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.ready);

    await core.writeAsBytes([0, 0, 0, 0]);
    // Both fixtures are 4 bytes, so a corrupt write can land in the same
    // ~1ms filesystem timestamp tick as the write before it and leave the
    // size/mtime/ctime re-check signature identical (measured: 8 distinct
    // micro-timestamps per 200 rapid writes here). Pin a distinct mtime so
    // the recheck fires deterministically.
    await core.setLastModified((await core.stat()).modified.add(const Duration(seconds: 1)));
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.missing);
    await core.writeAsBytes(files['model.gguf']!);
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.ready);
    await steering.delete();
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.repair);
    await core.delete();
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.missing);
    expect(requests, isEmpty);
  });
}
