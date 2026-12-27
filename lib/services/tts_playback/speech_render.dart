// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../models/zonos_accent.dart';
import '../expression/onnx_emotion_engine.dart';
import '../openai_tts_engine.dart';
import '../tts/zonos_engine.dart';
import '../tts_engine.dart';
import 'speech_direction.dart';
import 'speech_passages.dart';

/// Speech must never trigger the expression classifier's first-use download.
/// Limit the heavyweight ONNX session to one in flight and keep no message cache.
class LocalSpeechEmotion {
  bool _busy = false;

  static String classifierInput(String text) {
    const limit = 512;
    if (text.length <= limit) return text;
    final splitsPair = text.codeUnitAt(limit) & 0xfc00 == 0xdc00;
    return text.substring(0, splitsPair ? limit - 1 : limit);
  }

  Future<String?> read(String? root, String text) async {
    if (root == null || _busy || text.isEmpty) return null;
    _busy = true;
    try {
      final files = await OnnxEmotionEngine.installedFiles(p.join(root, 'models', 'emotion_classifier'));
      if (files == null) return null;
      final (model, vocab) = files;
      final scores = await OnnxEmotionEngine.classify(modelPath: model, vocabPath: vocab, text: classifierInput(text));
      return scores.isNotEmpty && scores.first.$2 >= 0.5 ? scores.first.$1 : null;
    } finally {
      _busy = false;
    }
  }
}

Future<File?> renderLine(TtsEngine engine, SpeechLine line, String voice, double speed) {
  if (engine is OpenAiTtsEngine && line.instruction != null) {
    return engine.generateAudio(line.text, voice, speed, instructions: line.instruction);
  }
  return engine.generateAudio(line.text, voice, speed);
}

Stream<Uint8List> renderZonosLines(
  ZonosEngine engine,
  SpeechDirector director,
  SpeechPassage part,
  ({String voice, ZonosAccent? accent}) speaker,
  int rate,
  bool Function() owned, {
  void Function(String)? onSpeaking,
}) async* {
  final plan = await director.preparePassage(part, current: owned);
  for (final line in plan.nativeRequests) {
    if (!owned()) throw const ZonosSpeechCancelled();
    if (line.pauseMs > 0) {
      if (onSpeaking == null) {
        yield Uint8List(2 * (rate * line.pauseMs ~/ 1000));
      } else {
        for (var ms = line.pauseMs; ms > 0 && owned(); ms -= 40) {
          await Future<void>.delayed(Duration(milliseconds: ms.clamp(1, 40)));
        }
      }
    } else if (line.text.isNotEmpty) {
      onSpeaking?.call(line.text);
      yield* engine.pcm(line.text, speaker.voice, accent: speaker.accent, delivery: line, rate: rate, device: onSpeaking != null, owned: owned);
    }
  }
}
