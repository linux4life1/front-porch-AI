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

import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/character_creator/creator_greetings.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.dart';

class CreatorGreetingWriter {
  final CreatorState state;

  CreatorGreetingWriter(this.state);

  Future<void> regenerateGreeting({required LLMProvider llmProvider, required int index}) {
    final box = index == 0 ? state.firstMessageController : _altBox(index);
    if (box == null) return Future.value();
    return _writeGreeting(llmProvider, index, direction: state.greetings.steerFor(box).text);
  }

  Future<void> addGreeting({required LLMProvider llmProvider}) {
    if (state.altGreetingControllers.length >= CreatorGreetings.maxAlternates) {
      return Future.value();
    }
    return _writeGreeting(llmProvider, state.altGreetingControllers.length + 1);
  }

  void deleteAlternate(int index) {
    final box = _altBox(index);
    if (box == null || state.greetings.busy) return;
    state.greetingSeeds = alignGreetingSeeds(state.greetingSeeds, state.altGreetingControllers.length)
      ..removeAt(index - 1);
    state.altGreetingControllers = [...state.altGreetingControllers]..removeAt(index - 1);
    state.greetings.forgetSteer(box);
    if (state.greetings.errorIndex != null) state.greetings.clearError();
    state.notify();
    WidgetsBinding.instance.addPostFrameCallback((_) => box.dispose());
  }

  Future<void> rewriteAll({required LLMProvider llmProvider}) async {
    final g = state.greetings;
    if (g.busy || state.generatedCard == null) return;
    g.rewritingAll = true;
    state.notify();
    var whole = true;
    for (var i = 0; i <= state.altGreetingControllers.length; i++) {
      await _writeGreeting(llmProvider, i, inPass: true);
      if (!g.rewritingAll || g.errorIndex == i) {
        whole = false;
        break;
      }
    }
    g.rewritingAll = false;
    if (whole) keepGreetings();
    state.notify();
  }

  void keepGreetings() {
    final g = state.greetings;
    final card = state.generatedCard;
    g.recipe = g.recipe.withProfileFingerprint(
      profileFingerprintOf(
        state.descController.text,
        state.personalityController.text,
        name: state.profile.fingerprintName(card?.name ?? ''),
      ),
    );
    if (card != null) stampGreetingRecipe(card, g.recipe);
    state.notify();
  }

  void stopGreeting() {
    final gen = state.greetings.activeGen;
    if (gen == null) return;
    gen.abort();
    state.greetings
      ..rewritingAll = false
      ..activeGen = null
      ..writingIndex = null
      ..writingText = '';
    state.notify();
  }

  Future<void> rereadOutfit({required LLMProvider llmProvider}) async {
    final g = state.greetings;
    if (g.busy || state.generatedCard == null) return;
    final llm = llmProvider.serviceForModel(state.selectedModelId);
    if (llm == null) {
      g.outfitError = _noModel(llmProvider);
      state.notify();
      return;
    }
    final gen = state.newGenService(llm);
    g
      ..rereadingOutfit = true
      ..outfitGen = gen
      ..outfitError = null;
    state.notify();
    final card = _greetingCard();
    final read = await gen.rereadOpeningWardrobe(card: card, recipe: g.recipe).catchError((Object e) {
      debugPrint('CharacterCreator: outfit re-read failed: $e');
      return null;
    });
    if (!identical(g.outfitGen, gen)) return; // the wizard moved on
    g
      ..outfitGen = null
      ..rereadingOutfit = false;
    if (read == null) {
      g.outfitError =
          'The outfit could not be read from the new first message. '
          'Nothing was changed. Try again, or edit it below.';
    } else {
      state.realismWorn = read.worn;
      state.realismCarrying = read.carrying;
      g.outfitReadFrom = card.firstMessage;
    }
    state.notify();
  }

  void keepOutfit() {
    state.greetings
      ..outfitReadFrom = state.firstMessageController.text
      ..outfitError = null;
    state.notify();
  }

  Future<void> _writeGreeting(LLMProvider llmProvider, int index, {String direction = '', bool inPass = false}) async {
    final g = state.greetings;
    final held = inPass ? g.writingIndex != null || g.rereadingOutfit : g.busy;
    if (held || state.generatedCard == null) return;
    final llm = llmProvider.serviceForModel(state.selectedModelId);
    if (llm == null) {
      g.setError(index, _noModel(llmProvider));
      state.notify();
      return;
    }
    final gen = state.newGenService(llm);
    g
      ..clearError()
      ..writingIndex = index
      ..writingText = ''
      ..activeGen = gen;
    state.notify();
    String? text;
    try {
      text = await gen.regenerateGreeting(
        card: _greetingCard(),
        index: index,
        direction: direction,
        recipe: g.recipe,
        onProgress: (s) {
          if (!identical(g.activeGen, gen)) return;
          g.writingText = s;
          state.notify();
        },
      );
    } catch (e) {
      debugPrint('CharacterCreator: greeting $index failed: $e');
    }
    if (!identical(g.activeGen, gen)) return; // stopped, or the wizard reset
    g
      ..activeGen = null
      ..writingIndex = null
      ..writingText = '';
    if (text == null) {
      g.setError(
        index,
        'Nothing came back from the model, so this greeting was left as it '
        'was. Check that your model is running, then try again.',
      );
    } else if (index == 0) {
      state.firstMessageController.text = text;
    } else if (index <= state.altGreetingControllers.length) {
      state.altGreetingControllers[index - 1].text = text;
    } else {
      state.altGreetingControllers = [...state.altGreetingControllers, state.newGreetingBox(text)];
      state.greetingSeeds = alignGreetingSeeds(state.greetingSeeds, state.altGreetingControllers.length);
    }
    state.notify();
  }

  CharacterCard _greetingCard() {
    final base = state.generatedCard!;
    return CharacterCard(
      name: base.name,
      description: state.descController.text,
      personality: state.personalityController.text,
      scenario: state.scenarioController.text,
      firstMessage: state.firstMessageController.text,
      alternateGreetings: [for (final c in state.altGreetingControllers) c.text],
      rawExtensions: base.rawExtensions,
    );
  }

  TextEditingController? _altBox(int index) =>
      index >= 1 && index <= state.altGreetingControllers.length ? state.altGreetingControllers[index - 1] : null;

  String _noModel(LLMProvider llmProvider) => llmProvider.hasManagedProcess
      ? 'The backend is not running. Start it, then try again.'
      : 'No model is ready. Pick or connect one in Setup, then try again.';
}
