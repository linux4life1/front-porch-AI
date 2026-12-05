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

enum ToolChoiceStyle { named, required, auto }

const kToolChoiceRequired = 'required';

class ToolChoiceStyleProbe {
  ToolChoiceStyleProbe();

  static final ToolChoiceStyleProbe instance = ToolChoiceStyleProbe();

  final Map<String, ToolChoiceStyle> _style = {};

  ToolChoiceStyle styleFor(String identity) {
    final remembered = _style[identity];
    if (remembered == null || remembered == ToolChoiceStyle.auto) {
      return ToolChoiceStyle.named;
    }
    return remembered;
  }

  ToolChoiceStyle startingStyleFor(String identity, {String? toolChoice}) {
    if (toolChoice == null || toolChoice.isEmpty) {
      return ToolChoiceStyle.auto;
    }
    if (toolChoice == kToolChoiceRequired) {
      return ToolChoiceStyle.required;
    }
    return styleFor(identity);
  }

  void remember(String identity, ToolChoiceStyle style) {
    if (style == ToolChoiceStyle.auto) return;
    _style[identity] = style;
  }

  void reset(String identity) => _style.remove(identity);

  @visibleForTesting
  void resetForTest() => _style.clear();
}
