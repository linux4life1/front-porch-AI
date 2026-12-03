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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';

import 'settings_base.dart';

class GenerationSettings with SettingsBase {
  static const String defaultSystemPrompt =
      "You are an immersive roleplay partner. Embody {{char}} completely — personality, appearance, thought processes, emotions, behaviors, and speech patterns. You may also roleplay as any side characters introduced.\n\nEngage with {{user}} by depicting {{char}}'s actions, emotions, and dialogue. Develop the plot slowly and organically while driving the scenario forward. Never write {{user}}'s speech, actions, or decisions — allow them full control of their character.\n\nWrite in a vivid, creative, varied, and descriptive style. Use rich sensory detail for the environment, people, and events. Make each reply unique and end with an action or dialogue to keep momentum.\n\nMaintain consistency with established details — clothing, time of day, location, and prior events. Stay in character at all times.";

  String _systemPrompt = defaultSystemPrompt;
  String _additionalSystemPrompt = '';
  String _groupSystemPrompt = '';
  String _additionalPostHistoryInstructions = '';

  Map<String, String> _promptPickerChoices = {};
  double _minP = 0.1;
  double _topP = 0.9;
  int _topK = 0; // 0 = disabled (both KoboldCpp and remote APIs treat it so)
  double _temperature = 0.7;
  double _repeatPenalty = 1.1;
  int _repeatPenaltyTokens = 1024;
  double _dryMultiplier = 0.0;
  bool _dynamicTempEnabled = false;
  double _dynamicTempRange = 0.7;
  bool _dynamicResponses = false;
  int _dynamicResponseInterval = 60;
  int _dynamicResponseMaxMessages = 3;

  int _dynamicResponsePacePeriods = 1;
  double _xtcThreshold = 0.1;
  double _xtcProbability = 0.0;
  int _maxLength = 2048;
  int _minLength = 0;

  static const List<String> kDefaultStopSequences = [
    "\nUser:",
    "\n###",
    "\nScenario:",
    "<END>",
    "</END>",
    "[END]",
    "<|end|>",
    "<START>",
    "\nSystem:",
    "\n(Note:",
    "\n[Note:",
    "\n{Note:",
  ];

  List<String> _stopSequences = List.of(kDefaultStopSequences);

  static const List<OutputSanitizerRule> kDefaultSanitizerRules = [
    OutputSanitizerRule(id: 0, find: '\u2014', replace: ' - '),
  ];

  bool _outputSanitizerEnabled = false;
  bool _sanitiseExistingHistory = false;
  List<OutputSanitizerRule> _outputSanitizerRules = List.of(kDefaultSanitizerRules);

  String get systemPrompt => _systemPrompt;
  String get additionalSystemPrompt => _additionalSystemPrompt;

  String get groupSystemPrompt => _groupSystemPrompt;
  String get additionalPostHistoryInstructions => _additionalPostHistoryInstructions;

  Map<String, String> get promptPickerChoices => Map.unmodifiable(_promptPickerChoices);

  Future<void> setPromptPickerChoice(String characterKey, String preset) async {
    _promptPickerChoices[characterKey] = preset;
    await prefs?.setString(k('prompt_picker_choices'), jsonEncode(_promptPickerChoices));
    notify();
  }

  Future<void> clearPromptPickerChoice(String characterKey) async {
    if (_promptPickerChoices.remove(characterKey) == null) return;
    await prefs?.setString(k('prompt_picker_choices'), jsonEncode(_promptPickerChoices));
    notify();
  }

  String withSystemPromptAddition(String base) => _appendPrompt(base, _additionalSystemPrompt);
  String withPostHistoryAddition(String base) => _additionalPostHistoryInstructions.trim().isEmpty
      ? base
      : '${_appendPrompt(base, _additionalPostHistoryInstructions)}\n';

  static String _appendPrompt(String base, String addition) {
    if (addition.trim().isEmpty) return base;
    return base.trim().isEmpty ? addition.trim() : '${base.trimRight()}\n\n${addition.trim()}';
  }

  double get minP => _minP;
  double get topP => _topP;
  int get topK => _topK;
  double get dryMultiplier => _dryMultiplier;
  double get temperature => _temperature;
  double get repeatPenalty => _repeatPenalty;
  int get repeatPenaltyTokens => _repeatPenaltyTokens;
  bool get dynamicTempEnabled => _dynamicTempEnabled;
  double get dynamicTempRange => _dynamicTempRange;
  bool get dynamicResponses => _dynamicResponses;
  int get dynamicResponseInterval => _dynamicResponseInterval;
  int get dynamicResponseMaxMessages => _dynamicResponseMaxMessages;
  int get dynamicResponsePacePeriods => _dynamicResponsePacePeriods;
  double get xtcThreshold => _xtcThreshold;
  double get xtcProbability => _xtcProbability;
  int get maxLength => _maxLength;
  int get minLength => _minLength;
  List<String> get stopSequences => List.unmodifiable(_stopSequences);
  bool get outputSanitizerEnabled => _outputSanitizerEnabled;
  bool get sanitiseExistingHistory => _sanitiseExistingHistory;
  List<OutputSanitizerRule> get outputSanitizerRules => List.unmodifiable(_outputSanitizerRules);

  void load() {
    _additionalSystemPrompt = prefs?.getString(k('additional_system_prompt')) ?? '';
    _groupSystemPrompt = prefs?.getString(k('group_system_prompt')) ?? '';
    _additionalPostHistoryInstructions = prefs?.getString(k('additional_post_history_instructions')) ?? '';
    final pickerJson = prefs?.getString(k('prompt_picker_choices'));
    if (pickerJson != null) {
      try {
        _promptPickerChoices = (jsonDecode(pickerJson) as Map).cast<String, String>();
      } catch (e) {
        debugPrint('[GenerationSettings] unreadable prompt_picker_choices: $e');
      }
    }

    _systemPrompt = prefs?.getString(k('system_prompt')) ?? _systemPrompt;
    _minP = prefs?.getDouble(k('min_p')) ?? _minP;
    _topP = prefs?.getDouble(k('top_p')) ?? _topP;
    _topK = prefs?.getInt(k('top_k')) ?? _topK;
    _dryMultiplier = prefs?.getDouble(k('dry_multiplier')) ?? _dryMultiplier;
    _temperature = prefs?.getDouble(k('temperature')) ?? _temperature;
    _repeatPenalty = prefs?.getDouble(k('repeat_penalty')) ?? _repeatPenalty;
    _repeatPenaltyTokens = prefs?.getInt(k('repeat_penalty_tokens')) ?? _repeatPenaltyTokens;
    _dynamicTempEnabled = prefs?.getBool(k('dynamic_temp_enabled')) ?? _dynamicTempEnabled;
    _dynamicTempRange = prefs?.getDouble(k('dynamic_temp_range')) ?? _dynamicTempRange;
    _dynamicResponses = prefs?.getBool(k('dynamic_responses')) ?? _dynamicResponses;
    _dynamicResponseInterval = prefs?.getInt(k('dynamic_response_interval')) ?? _dynamicResponseInterval;
    _dynamicResponsePacePeriods = (prefs?.getInt(k('dynamic_response_pace_periods')) ?? 1).clamp(1, 6);
    _dynamicResponseMaxMessages = prefs?.getInt(k('dynamic_response_max_messages')) ?? _dynamicResponseMaxMessages;
    _xtcThreshold = prefs?.getDouble(k('xtc_threshold')) ?? _xtcThreshold;
    _xtcProbability = prefs?.getDouble(k('xtc_probability')) ?? _xtcProbability;
    _maxLength = prefs?.getInt(k('max_length')) ?? _maxLength;
    _minLength = prefs?.getInt(k('min_length')) ?? _minLength;
    _stopSequences = prefs?.getStringList(k('stop_sequences')) ?? _stopSequences;
    const essentialStops = ['</END>', '[END]', '<|end|>', '<START>'];
    bool added = false;
    for (final s in essentialStops) {
      if (!_stopSequences.contains(s)) {
        _stopSequences.add(s);
        added = true;
      }
    }
    if (added) {
      prefs?.setStringList(k('stop_sequences'), _stopSequences);
    }

    _outputSanitizerEnabled = prefs?.getBool(k('output_sanitizer_enabled')) ?? _outputSanitizerEnabled;
    _sanitiseExistingHistory = prefs?.getBool(k('sanitise_existing_history')) ?? _sanitiseExistingHistory;
    final rulesJson = prefs?.getString(k('output_sanitizer_rules'));
    if (rulesJson != null) {
      try {
        _outputSanitizerRules = OutputSanitizerRule.listFromJson(jsonDecode(rulesJson) as List);
      } catch (_) { /* no-op */ }
    }
  }

  Future<void> setAdditionalSystemPrompt(String value) async {
    await prefs?.setString(k('additional_system_prompt'), value);
    _additionalSystemPrompt = value;
    notify();
  }

  Future<void> setAdditionalPostHistoryInstructions(String value) async {
    await prefs?.setString(k('additional_post_history_instructions'), value);
    _additionalPostHistoryInstructions = value;
    notify();
  }

  Future<void> setGroupSystemPrompt(String value) async {
    _groupSystemPrompt = value;
    await prefs?.setString(k('group_system_prompt'), value);
    notify();
  }

  Future<void> setSystemPrompt(String value) async {
    _systemPrompt = value;
    await prefs?.setString(k('system_prompt'), value);
    notify();
  }

  Future<void> setMinP(double value) async {
    _minP = value;
    await prefs?.setDouble(k('min_p'), value);
    notify();
  }

  Future<void> setTopP(double value) async {
    _topP = value;
    await prefs?.setDouble(k('top_p'), value);
    notify();
  }

  Future<void> setTopK(int value) async {
    _topK = value;
    await prefs?.setInt(k('top_k'), value);
    notify();
  }

  Future<void> setDryMultiplier(double value) async {
    _dryMultiplier = value;
    await prefs?.setDouble(k('dry_multiplier'), value);
    notify();
  }

  Future<void> setTemperature(double value) async {
    _temperature = value;
    await prefs?.setDouble(k('temperature'), value);
    notify();
  }

  Future<void> setRepeatPenalty(double value) async {
    _repeatPenalty = value;
    await prefs?.setDouble(k('repeat_penalty'), value);
    notify();
  }

  Future<void> setRepeatPenaltyTokens(int value) async {
    _repeatPenaltyTokens = value;
    await prefs?.setInt(k('repeat_penalty_tokens'), value);
    notify();
  }

  Future<void> setDynamicTempEnabled(bool value) async {
    _dynamicTempEnabled = value;
    await prefs?.setBool(k('dynamic_temp_enabled'), value);
    notify();
  }

  Future<void> setDynamicTempRange(double value) async {
    _dynamicTempRange = value;
    await prefs?.setDouble(k('dynamic_temp_range'), value);
    notify();
  }

  Future<void> setDynamicResponses(bool value) async {
    _dynamicResponses = value;
    await prefs?.setBool(k('dynamic_responses'), value);
    notify();
  }

  Future<void> setDynamicResponseInterval(int value) async {
    _dynamicResponseInterval = value;
    await prefs?.setInt(k('dynamic_response_interval'), value);
    notify();
  }

  Future<void> setDynamicResponseMaxMessages(int value) async {
    _dynamicResponseMaxMessages = value;
    await prefs?.setInt(k('dynamic_response_max_messages'), value);
    notify();
  }

  Future<void> setDynamicResponsePacePeriods(int value) async {
    _dynamicResponsePacePeriods = value.clamp(1, 6);
    await prefs?.setInt(k('dynamic_response_pace_periods'), _dynamicResponsePacePeriods);
    notify();
  }

  Future<void> setXtcThreshold(double value) async {
    _xtcThreshold = value;
    await prefs?.setDouble(k('xtc_threshold'), value);
    notify();
  }

  Future<void> setXtcProbability(double value) async {
    _xtcProbability = value;
    await prefs?.setDouble(k('xtc_probability'), value);
    notify();
  }

  Future<void> setMaxLength(int value) async {
    _maxLength = value;
    await prefs?.setInt(k('max_length'), value);
    notify();
  }

  Future<void> setMinLength(int value) async {
    _minLength = value;
    await prefs?.setInt(k('min_length'), value);
    notify();
  }

  Future<void> setStopSequences(List<String> value) async {
    _stopSequences = value;
    await prefs?.setStringList(k('stop_sequences'), value);
    notify();
  }

  Future<void> addStopSequence(String value) async {
    if (!_stopSequences.contains(value)) {
      _stopSequences.add(value);
      await prefs?.setStringList(k('stop_sequences'), _stopSequences);
      notify();
    }
  }

  Future<void> removeStopSequence(String value) async {
    if (_stopSequences.remove(value)) {
      await prefs?.setStringList(k('stop_sequences'), _stopSequences);
      notify();
    }
  }

  Future<void> setOutputSanitizerEnabled(bool value) async {
    _outputSanitizerEnabled = value;
    await prefs?.setBool(k('output_sanitizer_enabled'), value);
    if (!value) {
      _sanitiseExistingHistory = false;
      await prefs?.setBool(k('sanitise_existing_history'), false);
    }
    notify();
  }

  Future<void> setSanitiseExistingHistory(bool value) async {
    _sanitiseExistingHistory = value;
    await prefs?.setBool(k('sanitise_existing_history'), value);
    notify();
  }

  Future<void> setOutputSanitizerRules(List<OutputSanitizerRule> value) async {
    _outputSanitizerRules = value;
    await prefs?.setString(k('output_sanitizer_rules'), jsonEncode(value.map((r) => r.toJson()).toList()));
    notify();
  }
}
