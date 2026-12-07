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

import 'package:front_porch_ai/utils/reasoning_markers.dart';

class ReasoningTagWrapper {
  ReasoningTagWrapper({required this.wrap, this.salvage = false});

  final bool wrap;

  final bool salvage;

  bool _open = false;

  String onReasoning(String delta) {
    if (delta.isEmpty) return '';
    if (!wrap && !salvage) return '';
    if (_open) return delta;
    _open = true;
    return '<think>$delta';
  }

  String onContent(String delta) {
    if (delta.isEmpty) return '';
    if (_open) {
      _open = false;
      return '</think>\n$delta';
    }
    return delta;
  }

  String finish() {
    if (_open) {
      _open = false;
      return '</think>\n';
    }
    return '';
  }
}

class ReasoningIngest {
  ReasoningIngest({required bool wrap, bool salvage = false})
    : _tags = ReasoningTagWrapper(wrap: wrap, salvage: salvage),
      _markers = ReasoningMarkerRewriter(keep: wrap || salvage);

  final ReasoningTagWrapper _tags;
  final ReasoningMarkerRewriter _markers;

  String onReasoning(String delta) => _tags.onReasoning(delta);

  String onContent(String delta) {
    final rewritten = _markers.push(delta);
    if (rewritten.isEmpty) return '';
    return _tags.onContent(rewritten);
  }

  String finish() {
    final rest = _markers.finish();
    final fromMarkers = rest.isEmpty ? '' : _tags.onContent(rest);
    return '$fromMarkers${_tags.finish()}';
  }
}
