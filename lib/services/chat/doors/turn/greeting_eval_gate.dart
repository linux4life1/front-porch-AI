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

import 'dart:async';

import 'package:flutter/foundation.dart';

int _greetingEvalGen = 0;

const Object _kGreetingEvalToken = #_greetingEvalToken;
const Object _kGreetingEvalIndex = #_greetingEvalIndex;

@visibleForTesting
bool testPostGreetingEvalEntered = false;

class GreetingEvalGate {
  const GreetingEvalGate();

  int get gen => _greetingEvalGen;

  void bump() => _greetingEvalGen++;

  Map<Object?, Object?> zone(int token, int index) => {_kGreetingEvalToken: token, _kGreetingEvalIndex: index};

  bool isStale() {
    final token = Zone.current[_kGreetingEvalToken] as int?;
    if (token == null) return false;
    return token != _greetingEvalGen;
  }

  void markEntered() => testPostGreetingEvalEntered = true;

  void clearEntered() => testPostGreetingEvalEntered = false;
}
