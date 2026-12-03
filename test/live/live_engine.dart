// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

final String liveEngineBin = Platform.environment['KOBOLD_LIVE_BIN'] ?? '';

final String liveEngineModel = Platform.environment['KOBOLD_LIVE_MODEL'] ?? '';

String? get liveEngineSkip {
  if (liveEngineBin.isEmpty || liveEngineModel.isEmpty) {
    return 'set KOBOLD_LIVE_BIN and KOBOLD_LIVE_MODEL to run against a real '
        'KoboldCpp';
  }
  if (!File(liveEngineBin).existsSync()) return 'no engine at $liveEngineBin';
  if (!File(liveEngineModel).existsSync()) {
    return 'no model at $liveEngineModel';
  }
  return null;
}

Future<String> copyEngineInto(Directory folder) async {
  await folder.create(recursive: true);
  final copy = p.join(folder.path, p.basename(liveEngineBin));
  await File(liveEngineBin).copy(copy);
  if (!Platform.isWindows) await Process.run('chmod', ['+x', copy]);
  return copy;
}

Future<int> freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<Object?> liveGet(int port, String path) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    final response = await request.close().timeout(const Duration(seconds: 5));
    return jsonDecode(await utf8.decodeStream(response));
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<Object?> livePost(
  int port,
  String path,
  Map<String, Object?> body, {
  Duration timeout = const Duration(minutes: 2),
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.postUrl(Uri.parse('http://127.0.0.1:$port$path'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close().timeout(timeout);
    return jsonDecode(await utf8.decodeStream(response));
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

class LiveEngine {
  LiveEngine._(this.process);
  final Process process;
  final StringBuffer _log = StringBuffer();

  String get log => _log.toString();

  static Future<LiveEngine> start(String exe, List<String> args) async {
    final engine = LiveEngine._(await Process.start(exe, args));
    void keep(Stream<List<int>> stream) =>
        stream.transform(const Utf8Decoder(allowMalformed: true)).listen(engine._log.write);
    keep(engine.process.stdout);
    keep(engine.process.stderr);
    return engine;
  }

  List<String> printed(String name) =>
      RegExp('${RegExp.escape(name)}\\s*=\\s*(\\S+)').allMatches(log).map((m) => m.group(1)!).toList();

  Future<void> waitForPrinted(String name, int times, {Duration timeout = const Duration(minutes: 3)}) async {
    final deadline = DateTime.now().add(timeout);
    while (printed(name).length < times) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('the engine never printed "$name" $times time(s)');
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }
}

Future<String?> liveLoadedModel(int port) async {
  final body = await liveGet(port, '/api/v1/model');
  return body is Map ? body['result']?.toString() : null;
}

Future<double?> liveUptime(int port) async {
  final body = await liveGet(port, '/api/extra/perf');
  final value = body is Map ? body['uptime'] : null;
  return value is num ? value.toDouble() : null;
}

Future<int?> liveContextSize(int port) async {
  final body = await liveGet(port, '/api/extra/true_max_context_length');
  final value = body is Map ? body['value'] : null;
  return value is num ? value.toInt() : null;
}

Future<void> waitForLiveModel(int port, {Duration timeout = const Duration(minutes: 3)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final loaded = await liveLoadedModel(port);
    if (loaded != null && loaded != 'inactive') return;
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw StateError('the engine on port $port never reported a model');
}

Future<void> waitForLiveUnload(int port, {Duration timeout = const Duration(minutes: 1)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await liveLoadedModel(port) == 'inactive') return;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('the engine on port $port never finished unloading');
}

Future<void> stopLiveEnginesUnder(Directory root) async {
  await Process.run('pkill', ['-KILL', '-f', '^${RegExp.escape(root.path)}/']);
  await Future<void>.delayed(const Duration(milliseconds: 500));
}

Future<Set<int>> livePidsStartedFrom(String text) async {
  final out = await Process.run('pgrep', ['-f', '^${RegExp.escape(text)}']);
  return (out.stdout as String).split('\n').where((line) => line.trim().isNotEmpty).map(int.parse).toSet();
}
