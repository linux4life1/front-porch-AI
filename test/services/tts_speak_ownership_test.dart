// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/services.dart';

import '../golden/support/fakes_storage.dart';

void _mockAudioChannels() {
  for (final name in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(name),
      (MethodCall call) async => null,
    );
  }
}

class _CloudProbeStorage extends FakeStorageService {
  _CloudProbeStorage(this.baseUrl) {
    ttsSettings.setTtsEnabled(true);
    ttsSettings.setTtsEngine('openai');
    ttsSettings.setTtsVoiceModel('alloy');
    ttsSettings.setTtsConcurrency(2);
    ttsSettings.setTtsAudioLookahead(4);
    ttsSettings.setOpenaiTtsApiKey('test-key');
    ttsSettings.setOpenaiTtsModel('tts-1');
    ttsSettings.setOpenaiTtsBaseUrl(baseUrl);
    sttSettings.setCallBufferSentences(2);
  }

  final String baseUrl;
}

Uint8List _silentWav({int samples = 400, int rate = 8000}) {
  final dataBytes = samples * 2;
  final data = ByteData(44 + dataBytes);
  final bytes = data.buffer.asUint8List();
  bytes.setRange(0, 4, ascii.encode('RIFF'));
  data.setUint32(4, 36 + dataBytes, Endian.little);
  bytes.setRange(8, 12, ascii.encode('WAVE'));
  bytes.setRange(12, 16, ascii.encode('fmt '));
  data.setUint32(16, 16, Endian.little); // fmt chunk size
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little); // byte rate
  data.setUint16(32, 2, Endian.little); // block align
  data.setUint16(34, 16, Endian.little); // bits per sample
  bytes.setRange(36, 40, ascii.encode('data'));
  data.setUint32(40, dataBytes, Endian.little);
  return bytes;
}

Set<String> _generatedWavPaths() => Directory.systemTemp
    .listSync()
    .whereType<File>()
    .map((f) => f.path)
    .where((p) => p.split(Platform.pathSeparator).last.startsWith('openai_tts_'))
    .toSet();

Future<void> _pumpUntil(bool Function() done, {Duration timeout = const Duration(seconds: 10)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition never became true within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    _mockAudioChannels();
    // flutter_test installs an HttpOverrides that answers every request with
    HttpOverrides.global = null;
  });

  late HttpServer server;

  late List<String> requestedText;
  late Completer<void>? Function(String text) gateFor;

  setUp(() async {
    requestedText = [];
    gateFor = (_) => null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final body = await utf8.decoder.bind(req).join();
      final input = (jsonDecode(body) as Map)['input'] as String;
      requestedText.add(input);
      final gate = gateFor(input);
      if (gate != null) await gate.future;
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType('audio', 'wav')
        ..add(_silentWav());
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  TtsService makeTts() {
    final storage = _CloudProbeStorage('http://127.0.0.1:${server.port}');
    final tts = TtsService(storage, VoiceManager(storage));
    addTearDown(tts.dispose);
    return tts;
  }

  test('a reply that generates exactly ONE audio file keeps that file — the '
      'concat passthrough must not be followed by a cleanup that deletes it', () async {
    final tts = makeTts();
    final before = _generatedWavPaths();

    unawaited(tts.speak('Hi there friend.', messageId: 'm1'));

    await _pumpUntil(() => tts.isSpeaking && !tts.isGenerating);
    await Future<void>.delayed(const Duration(milliseconds: 250));

    expect(requestedText, hasLength(1), reason: 'one sentence, one request');
    expect(
      _generatedWavPaths().difference(before),
      isNotEmpty,
      reason:
          'the audio the user is about to hear (and that gets cached '
          'for instant replay) must still exist on disk at playback time',
    );

    await tts.stop();
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });

  test('a second Speak supersedes the first: the first must not play, must not '
      'take the cache, and must not switch off the Speak that replaced it', () async {
    final tts = makeTts();
    final gateA = Completer<void>();
    final gateB = Completer<void>();
    gateFor = (text) => text.contains('Alpha') ? gateA : gateB;

    final first = tts.speak('Alpha alpha alpha alpha.', messageId: 'A');
    await _pumpUntil(() => requestedText.length == 1);

    final second = tts.speak('Beta beta beta beta.', messageId: 'B');
    await _pumpUntil(() => requestedText.length == 2);
    expect(tts.currentMessageId, 'B', reason: 'the newer Speak owns the service once it has claimed state');

    gateA.complete();
    await first.timeout(
      const Duration(seconds: 3),
      onTimeout: () {}, // with the bug it blocks in playback; assert anyway
    );

    expect(
      tts.currentMessageId,
      'B',
      reason:
          'the superseded call cleared the new utterance\'s state on '
          'its way out — Speak looked dead while B was still generating',
    );
    expect(tts.isSpeaking, isTrue, reason: 'B is still the active utterance');
    expect(tts.isGenerating, isTrue, reason: 'B is still generating; only A finished, and A is nobody');

    gateB.complete();
    await tts.stop();
    await second.timeout(const Duration(seconds: 3), onTimeout: () {});
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
}
