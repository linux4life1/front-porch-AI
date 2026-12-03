// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;

void main() {
  test('empty Pockets encode to a non-empty JSON blob (not absent)', () {
    final empty = Pockets();
    expect(empty.isEmpty, isTrue);
    final encoded = jsonEncode(empty.toJson());
    expect(encoded, isNotEmpty);
    expect(encoded, isNot('null'));
    final back = Pockets.fromJson(jsonDecode(encoded));
    expect(back.isEmpty, isTrue);
    expect(back.toJson(), isA<Map>());
  });
}
