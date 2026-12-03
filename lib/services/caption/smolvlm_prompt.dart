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

const int kSmolVlmBos = 1;

const List<int> kSmolVlmUserPrefix = [11126, 42];

const int kSmolVlmFakeImage = 49189;

const int kSmolVlmImageToken = 49190;

const int kSmolVlmGlobalImg = 49152;

const int kSmolVlmNewline = 198;
const int kSmolVlmDoubleNewline = 1116;

const List<int> kSmolVlmInstruction = [37964, 451, 2443, 281, 2202, 30];

const int kSmolVlmEndOfUtterance = 49279;

const List<int> kSmolVlmAssistantSuffix = [198, 9519, 9531, 42];

const int kSmolVlmTokensPerFrame = 64;

int smolVlmRowColToken(int row, int col) => 49152 + (row - 1) * 6 + col;

List<int> buildSmolVlmPromptIds({required int rows, required int cols}) {
  final ids = <int>[kSmolVlmBos, ...kSmolVlmUserPrefix];
  for (var r = 1; r <= rows; r++) {
    for (var c = 1; c <= cols; c++) {
      ids.add(kSmolVlmFakeImage);
      ids.add(smolVlmRowColToken(r, c));
      ids.addAll(List.filled(kSmolVlmTokensPerFrame, kSmolVlmImageToken));
    }
    if (r < rows) ids.add(kSmolVlmNewline);
  }
  ids.add(kSmolVlmDoubleNewline);
  ids.add(kSmolVlmFakeImage);
  ids.add(kSmolVlmGlobalImg);
  ids.addAll(List.filled(kSmolVlmTokensPerFrame, kSmolVlmImageToken));
  ids.add(kSmolVlmFakeImage);
  ids.addAll(kSmolVlmInstruction);
  ids.add(kSmolVlmEndOfUtterance);
  ids.addAll(kSmolVlmAssistantSuffix);
  return ids;
}

class SmolVlmVocabDecoder {
  final Map<int, String> _idToToken;
  final Set<int> _specialIds;
  final Map<int, int> _charToByte;

  SmolVlmVocabDecoder._(this._idToToken, this._specialIds, this._charToByte);

  factory SmolVlmVocabDecoder.fromTokenizerJson(String jsonText) {
    final root = jsonDecode(jsonText) as Map<String, dynamic>;
    final vocab = ((root['model'] as Map<String, dynamic>)['vocab'] as Map<String, dynamic>);
    final idToToken = <int, String>{for (final e in vocab.entries) e.value as int: e.key};
    final special = <int>{};
    for (final t in (root['added_tokens'] as List<dynamic>? ?? const [])) {
      final m = t as Map<String, dynamic>;
      special.add(m['id'] as int);
      idToToken[m['id'] as int] = m['content'] as String;
    }
    return SmolVlmVocabDecoder._(idToToken, special, _buildCharToByte());
  }

  static Map<int, int> _buildCharToByte() {
    final bs = <int>[
      for (var b = 33; b <= 126; b++) b,
      for (var b = 161; b <= 172; b++) b,
      for (var b = 174; b <= 255; b++) b,
    ];
    final cs = List<int>.from(bs);
    var n = 0;
    for (var b = 0; b < 256; b++) {
      if (!bs.contains(b)) {
        bs.add(b);
        cs.add(256 + n);
        n++;
      }
    }
    return {for (var i = 0; i < bs.length; i++) cs[i]: bs[i]};
  }

  String decode(List<int> ids) {
    final bytes = <int>[];
    for (final id in ids) {
      if (_specialIds.contains(id)) continue;
      final token = _idToToken[id];
      if (token == null) continue;
      for (final rune in token.runes) {
        final b = _charToByte[rune];
        if (b != null) bytes.add(b);
      }
    }
    return utf8.decode(bytes, allowMalformed: true).trim();
  }
}
