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

import 'package:flutter/foundation.dart';

mixin TodayLine on ChangeNotifier {
  String? _todaySentence;

  String? todayObjectiveId;

  String? todayObjectiveText;

  void Function(String? held)? onTodayAbandoned;

  String? get todaySentence => _todaySentence;

  void setTodaySentence(String? value) {
    final next = value?.trim();
    _todaySentence = (next == null || next.isEmpty) ? null : next;
    notifyListeners();
  }

  void abandonToday() {
    final held = todaySentence;
    setTodaySentence(null);
    onTodayAbandoned?.call(held);
  }

  String? get todayLine => todaySentence;

  void clearTodayPointer() {
    _todaySentence = null;
    todayObjectiveId = null;
    todayObjectiveText = null;
    notifyListeners();
  }
}

class TodaySentence extends ChangeNotifier with TodayLine {}
