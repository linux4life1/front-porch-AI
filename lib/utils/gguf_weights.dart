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

class GGUFWeights {
  const GGUFWeights({
    required this.total,
    required this.perBlock,
    required this.experts,
    required this.tokenEmbedding,
    required this.output,
    required this.other,
    this.perBlockExperts = const [],
  });

  final int total;

  final List<int> perBlock;

  final int experts;

  final List<int> perBlockExperts;

  final int tokenEmbedding;

  final int output;

  final int other;

  static final RegExp _expert = RegExp(r'^blk\.\d+\.ffn_(up|down|gate|gate_up)_(ch|)exps');
  static final RegExp _block = RegExp(r'^blk\.(\d+)\.');

  factory GGUFWeights.fromTensorSizes(Map<String, int> sizes) {
    final blocks = <int, int>{};
    final blockExperts = <int, int>{};
    var experts = 0, tokenEmbedding = 0, output = 0, other = 0, total = 0;
    sizes.forEach((name, size) {
      total += size;
      final block = _block.firstMatch(name);
      if (block != null) {
        final index = int.parse(block.group(1)!);
        blocks[index] = (blocks[index] ?? 0) + size;
        if (_expert.hasMatch(name)) {
          experts += size;
          blockExperts[index] = (blockExperts[index] ?? 0) + size;
        }
      } else if (name.startsWith('token_embd')) {
        tokenEmbedding += size;
      } else if (name.startsWith('output.')) {
        output += size;
      } else {
        other += size;
      }
    });
    final order = blocks.keys.toList()..sort();
    return GGUFWeights(
      total: total,
      perBlock: [for (final i in order) blocks[i]!],
      perBlockExperts: [for (final i in order) blockExperts[i] ?? 0],
      experts: experts,
      tokenEmbedding: tokenEmbedding,
      output: output,
      other: other,
    );
  }

  bool get tiedOutput => output == 0 && tokenEmbedding > 0;
}
