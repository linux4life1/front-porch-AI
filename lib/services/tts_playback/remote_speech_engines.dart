// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../elevenlabs_tts_engine.dart';
import '../openai_tts_engine.dart';
import '../storage/settings/tts_settings.dart';
import '../tts_engine.dart';

/// Reuse the provider clients while picking up settings before each use.
class RemoteSpeechEngines {
  final _openAi = OpenAiTtsEngine();
  final _elevenLabs = ElevenLabsTtsEngine();

  TtsEngine configure(TtsSettings settings) {
    if (settings.ttsEngine == 'openai') {
      return _openAi
        ..apiKey = settings.openaiTtsApiKey
        ..model = settings.openaiTtsModel
        ..baseUrl = settings.openaiTtsBaseUrl;
    }
    return _elevenLabs
      ..apiKey = settings.elevenlabsApiKey
      ..model = settings.elevenlabsModel
      ..stability = settings.elevenlabsStability
      ..similarityBoost = settings.elevenlabsSimilarity
      ..style = settings.elevenlabsStyle;
  }
}
