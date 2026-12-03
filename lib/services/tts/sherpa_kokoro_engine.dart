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
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'package:front_porch_ai/services/services.dart';

class SherpaKokoroEngine {
  static const bundleUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2';

  static const String defaultVoice = 'af_heart';

  static const Map<String, int> speakerIds = {
    'af_alloy': 0,
    'af_aoede': 1,
    'af_bella': 2,
    'af_heart': 3,
    'af_jessica': 4,
    'af_kore': 5,
    'af_nicole': 6,
    'af_nova': 7,
    'af_river': 8,
    'af_sarah': 9,
    'af_sky': 10,
    'am_adam': 11,
    'am_echo': 12,
    'am_eric': 13,
    'am_fenrir': 14,
    'am_liam': 15,
    'am_michael': 16,
    'am_onyx': 17,
    'am_puck': 18,
    'am_santa': 19,
    'bf_alice': 20,
    'bf_emma': 21,
    'bf_isabella': 22,
    'bf_lily': 23,
    'bm_daniel': 24,
    'bm_fable': 25,
    'bm_george': 26,
    'bm_lewis': 27,
    'ef_dora': 28,
    'em_alex': 29,
    'ff_siwis': 30,
    'hf_alpha': 31,
    'hf_beta': 32,
    'hm_omega': 33,
    'hm_psi': 34,
    'if_sara': 35,
    'im_nicola': 36,
    'jf_alpha': 37,
    'jf_gongitsune': 38,
    'jf_nezumi': 39,
    'jf_tebukuro': 40,
    'jm_kumo': 41,
    'pf_dora': 42,
    'pm_alex': 43,
    'pm_santa': 44,
    'zf_xiaobei': 45,
    'zf_xiaoni': 46,
    'zf_xiaoxiao': 47,
    'zf_xiaoyi': 48,
    'zm_yunjian': 49,
    'zm_yunxi': 50,
    'zm_yunxia': 51,
    'zm_yunyang': 52,
  };

  static int resolveSpeakerId(String voice) {
    final exact = speakerIds[voice];
    if (exact != null) return exact;

    if (voice.length > 3 && voice[2] == '_') {
      final prefix = voice.substring(0, 2);
      for (final entry in speakerIds.entries) {
        if (entry.key.startsWith(prefix)) {
          debugPrint(
            '[Kokoro] voice "$voice" is not in this model; using '
            '"${entry.key}" (same language and gender) instead.',
          );
          return entry.value;
        }
      }
    }
    debugPrint(
      '[Kokoro] voice "$voice" is not in this model and has no same-language '
      'match; using "$defaultVoice".',
    );
    return speakerIds[defaultVoice]!;
  }

  static String modelDir(String root) => p.join(root, 'system', 'kokoro_models', 'sherpa-v1_0');

  static bool isModelPresent(String root) {
    final dir = modelDir(root);
    return File(p.join(dir, 'model.onnx')).existsSync() &&
        File(p.join(dir, 'voices.bin')).existsSync() &&
        File(p.join(dir, 'tokens.txt')).existsSync() &&
        Directory(p.join(dir, 'espeak-ng-data')).existsSync();
  }

  static Future<void> downloadModel(String root, {void Function(double fraction)? onProgress}) async {
    await ModelFetch.fetchAndExtractTarBz2(bundleUrl, modelDir(root), onProgress: onProgress);
    if (!isModelPresent(root)) {
      throw const FormatException('kokoro bundle extraction incomplete');
    }
  }

  SendPort? _worker;
  Future<void>? _starting;
  Future<void> _jobChain = Future.value();

  Future<void> warmUp(String root) {
    if (_worker != null) return Future.value();
    return _starting ??= _spawn(root).then((port) {
      _worker = port;
      _starting = null;
    });
  }

  static Future<SendPort> _spawn(String root) async {
    final dir = modelDir(root);
    final ready = ReceivePort();
    await Isolate.spawn(_workerMain, [ready.sendPort, dir]);
    final first = await ready.first;
    ready.close();
    if (first is String) throw StateError(first); // load error
    return first as SendPort;
  }

  Future<File> generate({
    required String root,
    required String text,
    required String voice,
    required double speed,
    required String outputPath,
  }) {
    final result = _jobChain.then((_) async {
      await warmUp(root);
      final reply = ReceivePort();
      _worker!.send([reply.sendPort, text, resolveSpeakerId(voice), speed, outputPath]);
      final res = await reply.first;
      reply.close();
      if (res is String) throw StateError(res);
      return File(outputPath);
    });
    _jobChain = result.then((_) {}, onError: (_) {});
    return result;
  }

  void shutdown() {
    _worker?.send(null);
    _worker = null;
    _starting = null;
  }

  static void _workerMain(List<Object?> args) {
    final replyTo = args[0] as SendPort;
    final dir = args[1] as String;
    sherpa.OfflineTts tts;
    try {
      initSherpaBindings();
      tts = sherpa.OfflineTts(
        sherpa.OfflineTtsConfig(
          model: sherpa.OfflineTtsModelConfig(
            kokoro: sherpa.OfflineTtsKokoroModelConfig(
              model: p.join(dir, 'model.onnx'),
              voices: p.join(dir, 'voices.bin'),
              tokens: p.join(dir, 'tokens.txt'),
              dataDir: p.join(dir, 'espeak-ng-data'),
              dictDir: p.join(dir, 'dict'),
              lexicon:
                  '${p.join(dir, 'lexicon-us-en.txt')},'
                  '${p.join(dir, 'lexicon-zh.txt')}',
            ),
            numThreads: cpuWorkerThreads(),
            debug: false,
          ),
        ),
      );
    } catch (e) {
      replyTo.send('kokoro model load failed: $e');
      return;
    }
    final jobs = ReceivePort();
    replyTo.send(jobs.sendPort);
    jobs.listen((msg) {
      if (msg == null) {
        tts.free();
        jobs.close();
        return;
      }
      final job = msg as List<Object?>;
      final reply = job[0] as SendPort;
      try {
        final audio = tts.generate(text: job[1] as String, sid: job[2] as int, speed: job[3] as double);
        if (audio.samples.isEmpty) {
          throw StateError('empty audio');
        }
        final ok = sherpa.writeWave(filename: job[4] as String, samples: audio.samples, sampleRate: audio.sampleRate);
        if (!ok) throw StateError('failed to write wav');
        reply.send(true);
      } catch (e) {
        reply.send('kokoro generate failed: $e');
      }
    });
  }
}
