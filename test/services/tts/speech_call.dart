// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/sentence_stream.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

/// Drive the real chat splitter, including the final flush after generation.
List<String> callChunks(String message, {required bool incremental}) {
  final sentences = <String>[];
  var rest = '';
  for (final delta in incremental ? message.split('') : [message]) {
    rest = drainCompleteSentences(rest + delta, sentences.add);
  }
  if (rest.isNotEmpty) sentences.add(rest);
  return sentences;
}

Future<List<SpeechLine>> planCall(TtsSettings settings, String message, {bool incremental = false, EmotionReader? readEmotion}) async {
  final sentences = callChunks(message, incremental: incremental);
  final director = SpeechDirector(settings, readEmotion: readEmotion);
  return director.passages(Stream.fromIterable(sentences)).asyncMap(director.preparePassage).expand((plan) => plan.lines).toList();
}
