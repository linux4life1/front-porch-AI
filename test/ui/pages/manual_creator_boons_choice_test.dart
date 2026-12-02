// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/pages/create_character_page/create_character_draft.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_saver.dart';

void main() {
  test('an explicit off on the manual creator is what the card stores', () {
    final draft = CreateCharacterDraft();
    addTearDown(draft.dispose);
    expect(draft.realismBoonsBogiesChoice, isNull);
    expect(extensionsForManualDraft(draft).boonsBogiesChoice, isNull);
    expect(draft.hasContent, isFalse);

    draft.realismBoonsBogiesChoice = false;
    expect(draft.hasContent, isTrue);
    expect(extensionsForManualDraft(draft).boonsBogiesChoice, isFalse);

    draft.reset();
    expect(draft.realismBoonsBogiesChoice, isNull);
    expect(draft.hasContent, isFalse);
    expect(extensionsForManualDraft(draft).boonsBogiesChoice, isNull);
  });
}
