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

class EvalTraffic {
  static final EvalTraffic current = EvalTraffic();

  final List<({String label, String lane, int promptChars, int outputChars, int ms})> _records = [];

  void record({
    required String label,
    required String lane,
    required int promptChars,
    required int outputChars,
    required int ms,
  }) {
    _records.add((label: label, lane: lane, promptChars: promptChars, outputChars: outputChars, ms: ms));
  }

  String? flushTurn() => _flush('');

  String? flushBackground() => _flush('background ');

  String? _flush(String tag) {
    if (_records.isEmpty) return null;
    final calls = _records.length;
    final prompt = _records.fold(0, (a, r) => a + r.promptChars);
    final out = _records.fold(0, (a, r) => a + r.outputChars);
    final ms = _records.fold(0, (a, r) => a + r.ms);
    String k(int chars) => chars >= 1000 ? '${(chars / 1000).toStringAsFixed(1)}k' : '$chars';
    final detail = _records
        .map(
          (r) =>
              '${r.label}(${r.lane}) ${k(r.promptChars)}→${k(r.outputChars)} '
              '${(r.ms / 1000).toStringAsFixed(2)}s',
        )
        .join(' · ');
    _records.clear();
    return '[EvalTraffic] $tag$calls call${calls == 1 ? '' : 's'} · '
        '${k(prompt)} prompt chars (≈${k(prompt ~/ 4)} tok) · '
        '${k(out)} out · ${(ms / 1000).toStringAsFixed(2)}s LLM time | '
        '$detail';
  }
}
