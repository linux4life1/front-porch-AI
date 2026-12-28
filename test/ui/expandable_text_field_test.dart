// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/pages/world_management/world_basics_section.dart';
import 'package:front_porch_ai/ui/pages/world_management/world_edit_draft.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

Widget _host(Widget field) => MaterialApp(
  theme: AppTheme.build(brightness: Brightness.light),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Padding(padding: const EdgeInsets.all(24), child: field),
    ),
  ),
);

Finder _editorField() =>
    find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));

void main() {
  testWidgets(
    'opens the named full-page editor; Cancel and Escape discard the draft',
    (tester) async {
      final controller = TextEditingController(text: 'First draft');
      addTearDown(controller.dispose);
      final changes = <String>[];
      await tester.pumpWidget(
        _host(
          ExpandableTextField(
            controller: controller,
            label: 'Description',
            hint: 'Write here...',
            onChanged: changes.add,
          ),
        ),
      );

      expect(find.byTooltip('Expand Description'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Description'),
        ),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);

      await tester.enterText(_editorField(), 'Thrown away');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(controller.text, 'First draft');
      expect(changes, isEmpty);

      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      await tester.enterText(_editorField(), 'Escaped draft');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(controller.text, 'First draft');
      expect(changes, isEmpty);
    },
  );

  testWidgets(
    'Apply commits changed text once, ignores unchanged text, and can clear the field',
    (tester) async {
      final controller = TextEditingController(text: 'First draft');
      addTearDown(controller.dispose);
      final changes = <String>[];
      await tester.pumpWidget(
        _host(
          ExpandableTextField(
            controller: controller,
            label: 'Description',
            onChanged: changes.add,
          ),
        ),
      );

      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      await tester.enterText(
        _editorField(),
        'First draft\n\nSecond paragraph.',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(controller.text, 'First draft\n\nSecond paragraph.');
      expect(changes, ['First draft\n\nSecond paragraph.']);

      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(changes, hasLength(1));

      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      await tester.enterText(_editorField(), '');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(controller.text, '');
      expect(changes, ['First draft\n\nSecond paragraph.', '']);
    },
  );

  testWidgets(
    'World description expands from its form draft and only dirties it on Apply',
    (tester) async {
      final draft = WorldEditDraft(null, startingPlaceId: 'existing-place');
      addTearDown(draft.nameController.dispose);
      addTearDown(draft.descController.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(brightness: Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => SingleChildScrollView(
                child: WorldBasicsSection(
                  pageContext: context,
                  pickerContext: context,
                  draft: draft,
                  setDialogState: (fn) => fn(),
                ),
              ),
            ),
          ),
        ),
      );

      final trigger = find.byTooltip('Expand Description (place prose)');
      await tester.ensureVisible(trigger);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.enterText(_editorField(), 'Discarded expanded prose');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(draft.descController.text, '');
      expect(draft.isDirty, isFalse);

      await tester.ensureVisible(trigger);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.enterText(
        _editorField(),
        'A fog-wrapped port.\n\nEvery rumor costs a coin.',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(
        draft.descController.text,
        'A fog-wrapped port.\n\nEvery rumor costs a coin.',
      );
      expect(draft.isDirty, isTrue);
    },
  );

  testWidgets(
    'disabled fields have no trigger; macro presets, help and validation survive expansion',
    (tester) async {
      final controller = StyledTextController(
        text: 'Hello {{user}}',
        preset: StyledTextPreset.macros,
      );
      addTearDown(controller.dispose);
      final changes = <String>[];

      await tester.pumpWidget(
        _host(
          ExpandableTextField(
            controller: controller,
            label: 'Description',
            enabled: false,
            onChanged: changes.add,
          ),
        ),
      );
      expect(find.byTooltip('Expand Description'), findsNothing);

      await tester.pumpWidget(
        _host(
          ExpandableTextField(
            controller: controller,
            label: 'Description',
            help: 'Write freely.',
            onChanged: changes.add,
            validator: (value) => value != null && value.contains('bad')
                ? 'That wording is not allowed.'
                : null,
          ),
        ),
      );
      expect(find.byTooltip('Expand Description'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand Description'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Write freely.'),
        ),
        findsOneWidget,
      );
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller, isA<StyledTextController>());
      expect(
        (editable.controller as StyledTextController).preset,
        StyledTextPreset.macros,
      );

      await tester.enterText(_editorField(), 'bad draft');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('That wording is not allowed.'), findsOneWidget);
      expect(changes, isEmpty);

      await tester.enterText(_editorField(), 'good draft');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(changes, ['good draft']);
    },
  );
}
