// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'gguf_hostile_support.dart';

void main() {
  test('a string length that reads back as negative stops the walk', () async {
    final read = await readHostile(
      'vision',
      ggufHeader([
        ('general.architecture', 8, ggufStr('llama')),
        ('tokenizer.ggml.tokens', 9, [...u32(8), ...u64(1 << 40), ...u64(0xFFFFFFFFFFFFFFF8)]),
      ]),
    );
    expect(read, ['llama', false]);
  });

  test('a list of numbers whose length reads back as negative stops the '
      'walk instead of going back to where it began', () async {
    const key = 'clip.hostile';
    final back = -(8 + key.length + 4 + 4 + 8);
    final read = await readHostile(
      'vision',
      ggufHeader([
        ('general.architecture', 8, ggufStr('llama')),
        (key, 9, [...u32(0), ...u64(back)]),
      ], kvCount: 1 << 40),
    );
    expect(read, ['llama', false]);
  });

  test('a list whose length in bytes wraps around to minus stops the walk', () async {
    const key = 'clip.abc';
    final read = await readHostile(
      'vision',
      ggufHeader([
        ('general.architecture', 8, ggufStr('llama')),
        (key, 9, [...u32(10), ...u64((1 << 61) - 4)]),
      ], kvCount: 1 << 40),
    );
    expect(read, ['llama', false]);
  });
}
