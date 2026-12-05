// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'gguf_hostile_support.dart';

void main() {
  test('a list whose length in bytes wraps around to minus stops the '
      'read', () async {
    final read = await readHostile(
      'model',
      ggufHeader([
        ('general.architecture', 8, ggufStr('llama')),
        ('abcdefgh', 9, [...u32(10), ...u64((1 << 61) - 4)]),
      ], kvCount: 1 << 40),
    );
    expect(read, isNull);
  });
}
