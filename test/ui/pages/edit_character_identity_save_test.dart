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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart' show ChipListEditor;

import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_storage.dart';

class _RepoWithCover extends FakeCharacterRepository {
  @override
  File? coverImageFileFor(CharacterCard card) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<CharacterCard? Function()> pumpAndCapture(WidgetTester tester) async {
    CharacterCard? saved;

    await tester.binding.setSurfaceSize(const Size(1280, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _RepoWithCover();
    final chat = FakeChatService();
    final storage = FakeStorageService();
    final worlds = FakeWorldRepository();
    addTearDown(repo.dispose);
    addTearDown(chat.dispose);
    addTearDown(storage.dispose);
    addTearDown(worlds.dispose);

    final card = CharacterCard(name: 'Malumbra the Oblivian', description: 'Wears things. Carries things.');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CharacterRepository>.value(value: repo),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<WorldRepository>.value(value: worlds),
        ],
        child: MaterialApp(
          home: EditCharacterPage(character: card, onSaveOverride: (c) async => saved = c),
        ),
      ),
    );

    return () => saved;
  }

  Future<void> addChip(WidgetTester tester, String label, String text) async {
    final editor = find.byWidgetPredicate((w) => w is ChipListEditor && w.label == label);
    expect(
      editor,
      findsOneWidget,
      reason:
          'the "$label" chip editor must be on the Details tab — if this '
          'fails the authoring surface moved, not the save guard',
    );

    final add = find.descendant(of: editor, matching: find.text('+ add'));
    await tester.scrollUntilVisible(add, 120, scrollable: find.byType(Scrollable).first);
    await tester.tap(add);
    await tester.pumpAndSettle();

    final field = find.descendant(of: editor, matching: find.byType(TextField));
    await tester.enterText(field, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: editor, matching: find.text(text)),
      findsOneWidget,
      reason:
          'the chip did not commit, so the save assertion below would be '
          'vacuous',
    );
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('wardrobe typed on an ordinary card survives Save', (tester) async {
    final captured = await pumpAndCapture(tester);
    await tester.pumpAndSettle();

    await addChip(tester, 'Wearing', 'red sundress');
    await addChip(tester, 'Carrying', 'candy bar');
    await save(tester);

    final ext = captured()?.frontPorchExtensions;
    expect(
      ext,
      isNotNull,
      reason:
          'THE BUG: with realism off and no prior extensions the whole '
          'block was skipped, so the card reached the PNG writer with '
          'frontPorchExtensions still null — "About to save PNG with '
          'extensions: false" in the report',
    );

    final pockets = Pockets.fromJson(ext!.inventory);
    expect(pockets.worn.map((i) => i.name), contains('red sundress'));
    expect(pockets.carrying.map((i) => i.name), contains('candy bar'));
  });

  testWidgets('so do the other identity chips saved through the same guard', (tester) async {
    final captured = await pumpAndCapture(tester);
    await tester.pumpAndSettle();

    await addChip(tester, 'Long-term goals', 'open her own bakery');
    await addChip(tester, 'Drawn to', 'thunderstorms');
    await addChip(tester, 'Put off by', 'being interrupted');
    await save(tester);

    final ext = captured()?.frontPorchExtensions;
    expect(ext, isNotNull);
    expect(ext!.ambitions, contains('open her own bakery'));
    expect(ext.likes, contains('thunderstorms'));
    expect(ext.dislikes, contains('being interrupted'));
  });

  testWidgets('an untouched card is still left alone', (tester) async {
    // library the first time it was opened, and stamp a stableId on cards that
    final captured = await pumpAndCapture(tester);
    await tester.pumpAndSettle();

    await save(tester);

    expect(captured()?.frontPorchExtensions, isNull);
  });
}
