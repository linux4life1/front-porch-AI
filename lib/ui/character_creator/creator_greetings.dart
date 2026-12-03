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

import 'package:front_porch_ai/services/services.dart';

class CreatorGreetings {
  static const maxAlternates = kMaxAlternateGreetings;

  int? writingIndex;

  String writingText = '';

  CharacterGenService? activeGen;

  String? errorText;
  int? errorIndex;

  GreetingRecipe recipe = const GreetingRecipe();

  String? outfitReadFrom;

  bool firstMessageChangedFrom(String current) {
    final from = outfitReadFrom;
    return from != null && current.trim() != from.trim();
  }

  bool rereadingOutfit = false;
  CharacterGenService? outfitGen;
  String? outfitError;

  final Map<TextEditingController, TextEditingController> _steers = {};

  bool rewritingAll = false;

  bool get busy => writingIndex != null || rereadingOutfit || rewritingAll;

  TextEditingController steerFor(TextEditingController box) => _steers.putIfAbsent(box, TextEditingController.new);

  void forgetSteer(TextEditingController box) {
    final steer = _steers.remove(box);
    if (steer != null) _disposeLater(steer);
  }

  void setError(int index, String text) {
    errorIndex = index;
    errorText = text;
  }

  void clearError() {
    errorIndex = null;
    errorText = null;
  }

  void reset({GreetingRecipe next = const GreetingRecipe(), String? outfitFrom}) {
    stopAll();
    for (final steer in _steers.values) {
      _disposeLater(steer);
    }
    _steers.clear();
    clearError();
    recipe = next;
    outfitReadFrom = outfitFrom;
    outfitError = null;
  }

  void stopAll() {
    activeGen?.abort();
    activeGen = null;
    writingIndex = null;
    writingText = '';
    outfitGen?.abort();
    outfitGen = null;
    rereadingOutfit = false;
    rewritingAll = false;
  }

  void dispose() {
    stopAll();
    for (final steer in _steers.values) {
      steer.dispose();
    }
    _steers.clear();
  }

  static void _disposeLater(TextEditingController c) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
}
