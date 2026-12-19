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

import 'package:front_porch_ai/services/cpu_topology.dart';

import 'settings_base.dart';

bool acceptsDeliveryInstructions(String model) => const {'gpt-4o-mini-tts', 'gpt-4o-mini-tts-2025-03-20', 'gpt-4o-mini-tts-2025-12-15'}.contains(model);

enum SpeechMode { off, automatic, directed }

class TtsSettings with SettingsBase {
  SpeechMode _speechMode = SpeechMode.off;
  int _expressionIntensity = 70;
  SpeechMode get speechMode => _speechMode;
  int get expressionIntensity => _expressionIntensity;

  String get expressionEngine => switch (_ttsEngine) {
    'zonos3' => 'zonos3',
    'elevenlabs' when _elevenlabsModel == 'eleven_v3' => 'eleven_v3',
    'openai' when acceptsDeliveryInstructions(_openaiTtsModel) => 'gpt-4o-mini-tts',
    _ => 'plain',
  };

  String get expressionExample =>
      speechMode == SpeechMode.automatic ? '"Stay close. They might hear us," she whispered.' : '"[whispers] Stay close. They might hear us."';

  String get expressionHelp => switch (speechMode) {
    SpeechMode.off => 'Use the usual voice. Choose Automatic to follow the mood or Directed to follow speaker cues.',
    SpeechMode.automatic => 'Follow dialogue and nearby narration. Try “Stay close,” she whispered.',
    SpeechMode.directed => 'Ask characters to add cues like *whispers* before dialogue. You can also use [happy] or [neutral]. Cues stay visible in chat.',
  };

  String expressionNote({required bool ready}) {
    if (!ttsEnabled) return 'Turn on text-to-speech to hear replies.';
    return switch (expressionEngine) {
      'zonos3' when !ready => 'Install or repair ZONOS3 and use an up-to-date app to hear expression.',
      'zonos3' => 'ZONOS3 changes tone and pace locally. Sound cues like [laughs] are skipped.',
      'eleven_v3' => 'ElevenLabs v3 can perform sounds like [laughs]. Speech uses your connected account.',
      'gpt-4o-mini-tts' =>
        'Your provider receives delivery instructions and may bill each change of tone separately. OpenAI plans to retire this model on January 6, 2027.',
      _ => 'This voice skips cues and reads the words normally. Choose ZONOS3 or ElevenLabs v3 for expression.',
    };
  }

  String speechDirectionPrompt({required bool Function() zonosReady}) {
    if (!ttsEnabled || speechMode != SpeechMode.directed || expressionEngine == 'plain' || expressionIntensity == 0) return '';
    if (expressionEngine == 'zonos3' && !zonosReady()) return '';
    final sound = expressionEngine == 'eleven_v3' ? ', *laughs* or *sighs*' : '';
    return '\n\nFor spoken dialogue only, you may occasionally put a short delivery cue like *whispers*, [angry] or [happy]$sound '
        'immediately before the words it affects. Keep the dialogue natural. Skip cues in narration, code and structured output.';
  }

  Future<void> setExpression({Object? mode, Object? intensity}) async {
    final choice = SpeechMode.values.where((v) => v.name == mode).firstOrNull;
    var changed = false;
    if (choice != null && choice != _speechMode) {
      changed = true;
      _speechMode = choice;
      await prefs?.setString(k('tts_expression'), choice.name);
    }
    if (intensity is int && intensity >= 0 && intensity <= 100 && intensity != _expressionIntensity) {
      changed = true;
      _expressionIntensity = intensity;
      await prefs?.setInt(k('tts_expression_intensity'), intensity);
    }
    if (changed) notify();
  }

  bool _ttsEnabled = false;
  String _ttsEngine = 'kokoro';
  String _previousNonZonosEngine = 'kokoro';
  final _engineVoices = <String, String>{};
  String _ttsVoiceModel = ''; // voice key, e.g. 'af_heart' or 'en_US-lessac-medium'
  double _ttsSpeechRate = 1.0;
  bool _ttsAutoPlay = false;
  String _openaiTtsApiKey = '';
  String _openaiTtsModel = 'tts-1';
  String _openaiTtsBaseUrl = 'https://api.openai.com/v1';
  String _elevenlabsApiKey = '';
  String _elevenlabsModel = 'eleven_flash_v2_5';
  double _elevenlabsStability = 0.5;
  double _elevenlabsSimilarity = 0.75;
  double _elevenlabsStyle = 0.0;
  bool _ttsNarrateQuotedOnly = false;
  bool _ttsIgnoreAsterisks = false;
  bool _ttsReplaceCurlyQuotes = false;
  int _ttsConcurrency = ttsWorkerDefault();
  int _ttsAudioLookahead = 6;
  double _directorDelay = 15.0;
  int _directorTurnBudget = 0;

  bool get ttsEnabled => _ttsEnabled;
  String get ttsEngine => _ttsEngine;
  String get previousNonZonosEngine => _previousNonZonosEngine;
  String get zonosGlobalVoice => _ttsEngine == 'zonos3' ? _ttsVoiceModel : _engineVoices['zonos3'] ?? prefs?.getString(k('tts_voice_for_zonos3')) ?? '';
  // Deletion may run in a different app process from the global picker.
  // Preserve both the active local choice and the last persisted selection.
  Future<bool> isZonosGlobalVoice(String id) async {
    if (zonosGlobalVoice == id) return true;
    final settings = prefs;
    if (settings == null) return false;
    await settings.reload();
    final active = settings.getString(k('tts_engine')) == 'zonos3';
    return settings.getString(k(active ? 'tts_voice_model' : 'tts_voice_for_zonos3')) == id || zonosGlobalVoice == id;
  }

  String get ttsVoiceModel => _ttsVoiceModel;
  double get ttsSpeechRate => _ttsSpeechRate;
  bool get ttsAutoPlay => _ttsAutoPlay;
  String get openaiTtsApiKey => _openaiTtsApiKey;
  String get openaiTtsModel => _openaiTtsModel;
  String get openaiTtsBaseUrl => _openaiTtsBaseUrl;
  String get elevenlabsApiKey => _elevenlabsApiKey;
  String get elevenlabsModel => _elevenlabsModel;
  double get elevenlabsStability => _elevenlabsStability;
  double get elevenlabsSimilarity => _elevenlabsSimilarity;
  double get elevenlabsStyle => _elevenlabsStyle;
  bool get ttsNarrateQuotedOnly => _ttsNarrateQuotedOnly;
  bool get ttsIgnoreAsterisks => _ttsIgnoreAsterisks;
  bool get ttsReplaceCurlyQuotes => _ttsReplaceCurlyQuotes;
  int get ttsConcurrency => _ttsConcurrency.clamp(1, 8);
  int get ttsAudioLookahead => _ttsAudioLookahead;
  double get directorDelay => _directorDelay;

  int get directorTurnBudget => _directorTurnBudget;

  void load() {
    final mode = prefs?.getString(k('tts_expression'));
    _speechMode = SpeechMode.values.where((v) => v.name == mode).firstOrNull ?? SpeechMode.off;
    _expressionIntensity = (prefs?.getInt(k('tts_expression_intensity')) ?? 70).clamp(0, 100);
    _ttsEnabled = prefs?.getBool(k('tts_enabled')) ?? false;
    _ttsEngine = prefs?.getString(k('tts_engine')) ?? 'kokoro';
    _previousNonZonosEngine = prefs?.getString(k('tts_previous_non_zonos_engine')) ?? 'kokoro';
    _ttsVoiceModel = prefs?.getString(k('tts_voice_model')) ?? '';
    _ttsSpeechRate = prefs?.getDouble(k('tts_speech_rate')) ?? 1.0;
    _ttsAutoPlay = prefs?.getBool(k('tts_auto_play')) ?? false;
    _openaiTtsApiKey = prefs?.getString(k('openai_tts_api_key')) ?? '';
    _ttsConcurrency = (prefs?.getInt(k('tts_concurrency')) ?? ttsWorkerDefault()).clamp(1, 8);
    _ttsAudioLookahead = prefs?.getInt(k('tts_audio_lookahead')) ?? 6;
    _openaiTtsModel = prefs?.getString(k('openai_tts_model')) ?? 'tts-1';
    _openaiTtsBaseUrl = prefs?.getString(k('openai_tts_base_url')) ?? 'https://api.openai.com/v1';
    _elevenlabsApiKey = prefs?.getString(k('elevenlabs_api_key')) ?? '';
    _elevenlabsModel = prefs?.getString(k('elevenlabs_model')) ?? 'eleven_flash_v2_5';
    _elevenlabsStability = prefs?.getDouble(k('elevenlabs_stability')) ?? 0.5;
    _elevenlabsSimilarity = prefs?.getDouble(k('elevenlabs_similarity')) ?? 0.75;
    _elevenlabsStyle = prefs?.getDouble(k('elevenlabs_style')) ?? 0.0;
    _ttsNarrateQuotedOnly = prefs?.getBool(k('tts_narrate_quoted_only')) ?? false;
    _ttsIgnoreAsterisks = prefs?.getBool(k('tts_ignore_asterisks')) ?? false;
    _ttsReplaceCurlyQuotes = prefs?.getBool(k('tts_replace_curly_quotes')) ?? false;
    _directorDelay = prefs?.getDouble(k('director_delay')) ?? 15.0;
    _directorTurnBudget = prefs?.getInt(k('director_turn_budget')) ?? 0;
  }

  Future<void> setTtsEnabled(bool value) async {
    _ttsEnabled = value;
    await prefs?.setBool(k('tts_enabled'), value);
    notify();
  }

  Future<void> setTtsEngine(String value) async {
    final previous = _ttsEngine;
    if (previous == value) return;
    final priorVoice = _engineVoices[previous] = _ttsVoiceModel;
    _ttsEngine = value;
    _ttsVoiceModel = _engineVoices[value] ?? prefs?.getString(k('tts_voice_for_$value')) ?? '';
    if (value == 'zonos3') {
      _previousNonZonosEngine = previous;
      await prefs?.setString(k('tts_previous_non_zonos_engine'), previous);
    }
    await prefs?.setString(k('tts_voice_for_$previous'), priorVoice);
    await prefs?.setString(k('tts_engine'), value);
    await prefs?.setString(k('tts_voice_model'), _ttsVoiceModel);
    notify();
  }

  Future<void> setTtsVoiceModel(String value) async {
    _ttsVoiceModel = value;
    await prefs?.setString(k('tts_voice_model'), value);
    notify();
  }

  Future<void> setTtsSpeechRate(double value) async {
    _ttsSpeechRate = value;
    await prefs?.setDouble(k('tts_speech_rate'), value);
    notify();
  }

  Future<void> setTtsAutoPlay(bool value) async {
    _ttsAutoPlay = value;
    await prefs?.setBool(k('tts_auto_play'), value);
    notify();
  }

  Future<void> setOpenaiTtsApiKey(String value) async {
    _openaiTtsApiKey = value;
    await prefs?.setString(k('openai_tts_api_key'), value);
    notify();
  }

  Future<void> setOpenaiTtsModel(String value) async {
    _openaiTtsModel = value;
    await prefs?.setString(k('openai_tts_model'), value);
    notify();
  }

  Future<void> setOpenaiTtsBaseUrl(String value) async {
    _openaiTtsBaseUrl = value;
    await prefs?.setString(k('openai_tts_base_url'), value);
    notify();
  }

  Future<void> setElevenlabsApiKey(String value) async {
    _elevenlabsApiKey = value;
    await prefs?.setString(k('elevenlabs_api_key'), value);
    notify();
  }

  Future<void> setElevenlabsModel(String value) async {
    _elevenlabsModel = value;
    await prefs?.setString(k('elevenlabs_model'), value);
    notify();
  }

  Future<void> setElevenlabsStability(double value) async {
    _elevenlabsStability = value.clamp(0.0, 1.0);
    await prefs?.setDouble(k('elevenlabs_stability'), _elevenlabsStability);
    notify();
  }

  Future<void> setElevenlabsSimilarity(double value) async {
    _elevenlabsSimilarity = value.clamp(0.0, 1.0);
    await prefs?.setDouble(k('elevenlabs_similarity'), _elevenlabsSimilarity);
    notify();
  }

  Future<void> setElevenlabsStyle(double value) async {
    _elevenlabsStyle = value.clamp(0.0, 1.0);
    await prefs?.setDouble(k('elevenlabs_style'), _elevenlabsStyle);
    notify();
  }

  Future<void> setTtsNarrateQuotedOnly(bool value) async {
    _ttsNarrateQuotedOnly = value;
    await prefs?.setBool(k('tts_narrate_quoted_only'), value);
    notify();
  }

  Future<void> setTtsIgnoreAsterisks(bool value) async {
    _ttsIgnoreAsterisks = value;
    await prefs?.setBool(k('tts_ignore_asterisks'), value);
    notify();
  }

  Future<void> setTtsReplaceCurlyQuotes(bool value) async {
    _ttsReplaceCurlyQuotes = value;
    await prefs?.setBool(k('tts_replace_curly_quotes'), value);
    notify();
  }

  Future<void> setTtsConcurrency(int value) async {
    _ttsConcurrency = value.clamp(1, 8);
    await prefs?.setInt(k('tts_concurrency'), _ttsConcurrency);
    notify();
  }

  Future<void> setTtsAudioLookahead(int value) async {
    _ttsAudioLookahead = value.clamp(1, 32);
    await prefs?.setInt(k('tts_audio_lookahead'), _ttsAudioLookahead);
    notify();
  }

  Future<void> setDirectorDelay(double value) async {
    _directorDelay = value.clamp(0.5, 60.0);
    await prefs?.setDouble(k('director_delay'), _directorDelay);
    notify();
  }

  Future<void> setDirectorTurnBudget(int value) async {
    _directorTurnBudget = value.clamp(0, kMaxDirectorTurnBudget);
    await prefs?.setInt(k('director_turn_budget'), _directorTurnBudget);
    notify();
  }
}

const int kMaxDirectorTurnBudget = 50;
