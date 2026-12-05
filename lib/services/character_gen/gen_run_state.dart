// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/character_gen/greeting_recipe.dart';
import 'package:front_porch_ai/services/llm_service.dart';

class GenRunState {
  GenRunState(this.llm, {Duration Function(int attempt)? retryDelay}) : retryDelay = retryDelay ?? defaultRetryDelay;

  final LLMService llm;

  final Duration Function(int attempt) retryDelay;

  static Duration defaultRetryDelay(int attempt) => Duration(seconds: 2 * (1 << (attempt - 1)));

  String? lastFailure;

  bool refused = false;

  String? lastRawOutput;
  String? generatedImagePrompt;

  GreetingRecipe? greetingRecipe;

  int generationEpoch = 0;
  bool aborted = false;
  bool reasoningEnabled = false;

  bool abortInFlight = true;

  bool includeDynamicMacros = false;

  NarrativeVoice narrativeVoice = NarrativeVoice.defaults;
  String narrativeSex = '';

  bool isStale(int epoch) => aborted || generationEpoch != epoch;

  int beginRun({required bool abortInFlight, required bool reasoningEnabled, required bool includeDynamicMacros}) {
    generationEpoch++;
    aborted = false;
    lastFailure = null;
    refused = false;
    this.abortInFlight = abortInFlight;
    if (abortInFlight) llm.abortGeneration();
    this.reasoningEnabled = reasoningEnabled;
    this.includeDynamicMacros = includeDynamicMacros;
    return generationEpoch;
  }
}
