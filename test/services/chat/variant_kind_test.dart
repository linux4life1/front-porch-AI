// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/chat.dart';

void main() {
  group('usesGreetingPicker', () {
    test('only the opening message with alternates and no regen swipes is a greet', () {
      // Opening message, alternate greets present, one swipe: a greet.
      expect(
        usesGreetingPicker(messageIndex: 0, isUser: false, greetCount: 3, swipeCount: 1), isTrue,
      );
      // Pre-existing regen swipes on the opening message are not greets.
      expect(
        usesGreetingPicker(messageIndex: 0, isUser: false, greetCount: 3, swipeCount: 4), isFalse,
      );
      // Later messages are never greets.
      expect(
        usesGreetingPicker(messageIndex: 2, isUser: false, greetCount: 3, swipeCount: 1), isFalse,
      );
      // A user reply ends the greet picker.
      expect(
        usesGreetingPicker(messageIndex: 0, isUser: false, greetCount: 3, swipeCount: 1, userHasReplied: true), isFalse,
      );
    });
  });

  group('buildVariantOptions kind', () {
    test('each row carries the kind it was built with, on disk and on screen', () {
      final greets = buildVariantOptions(['Hi there', 'Hey you'], 0, kind: VariantKind.greet);
      expect(greets.every((r) => r.kind == VariantKind.greet), isTrue);
      expect(greets.first.toJson()['kind'], 'greet');
      expect(variantKindLabel(greets.first.kind), 'Greet');

      final regens = buildVariantOptions(['First swipe', 'Second swipe'], 1, kind: VariantKind.regen);
      expect(regens.every((r) => r.kind == VariantKind.regen), isTrue);
      expect(regens.last.toJson()['kind'], 'regen');
      expect(variantKindLabel(regens.last.kind), 'Regen');
    });
  });
}
