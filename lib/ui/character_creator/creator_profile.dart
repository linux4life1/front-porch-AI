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

import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/services.dart';

class CreatorProfile {
  GenPausedRun? paused;

  bool completed = false;

  IdentityFacts? facts;

  bool rewriting = false;
  ProfileStreamView stream = const ProfileStreamView();
  CharacterGenService? activeGen;

  String? error;

  bool rereadingFacts = false;
  CharacterGenService? factsGen;
  String? factsError;

  bool continuing = false;

  final steer = TextEditingController();

  bool transcriptOpen = false;

  bool get busy => rewriting || rereadingFacts || continuing;

  bool profileChangedSince(String description, String personality, GreetingRecipe recipe, {String name = ''}) {
    final stamp = recipe.profileFingerprint;
    if (stamp.isEmpty) return false;
    return profileFingerprintOf(description, personality, name: name) != stamp;
  }

  String fingerprintName(String cardName) => paused?.inputs.name ?? cardName;

  void reset() {
    stopAll();
    paused = null;
    completed = false;
    facts = null;
    error = null;
    factsError = null;
    steer.clear();
    transcriptOpen = false;
  }

  void stopAll() {
    activeGen?.abort();
    activeGen = null;
    rewriting = false;
    stream = const ProfileStreamView();
    factsGen?.abort();
    factsGen = null;
    rereadingFacts = false;
    continuing = false;
  }

  void dispose() {
    stopAll();
    steer.dispose();
  }
}

enum ReviewRewrite { dialogue, lorebook }

class CreatorReview {
  final dialogueSteer = TextEditingController();
  final loreSteer = TextEditingController();

  final Map<ReviewRewrite, CharacterGenService> _runs = {};
  final Map<ReviewRewrite, String> _errors = {};

  String dialogueText = '';

  bool writing(ReviewRewrite kind) => _runs.containsKey(kind);
  CharacterGenService? runOf(ReviewRewrite kind) => _runs[kind];
  String? errorOf(ReviewRewrite kind) => _errors[kind];

  bool get busy => _runs.isNotEmpty;

  void start(ReviewRewrite kind, CharacterGenService gen) {
    _runs[kind] = gen;
    _errors.remove(kind);
    if (kind == ReviewRewrite.dialogue) dialogueText = '';
  }

  bool finish(ReviewRewrite kind, CharacterGenService gen) {
    if (!identical(_runs[kind], gen)) return false;
    _runs.remove(kind);
    if (kind == ReviewRewrite.dialogue) dialogueText = '';
    return true;
  }

  void setError(ReviewRewrite kind, String text) => _errors[kind] = text;

  void stop(ReviewRewrite kind) {
    _runs.remove(kind)?.abort();
    if (kind == ReviewRewrite.dialogue) dialogueText = '';
  }

  void reset() {
    for (final kind in ReviewRewrite.values) {
      stop(kind);
    }
    _errors.clear();
    dialogueSteer.clear();
    loreSteer.clear();
  }

  void dispose() {
    for (final kind in ReviewRewrite.values) {
      stop(kind);
    }
    dialogueSteer.dispose();
    loreSteer.dispose();
  }
}
