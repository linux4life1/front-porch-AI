// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_browse/stoop_browse_filters.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/theme/themes/plum_theme.dart';

void main() {
  testWidgets(
    'mounted Stoop surfaces and actions follow palette and brightness',
    (tester) async {
      final content = Builder(
        builder: (context) => Scaffold(
          backgroundColor: stoopBg0(context),
          body: Container(
            key: const Key('panel'),
            decoration: stoopPanel(context),
            child: Column(
              children: [
                StoopBrowseTypeChips(type: 'all', onSelected: (_) {}),
                const StoopBadge(StoopBadgeKind.world),
                StoopAmberButton(label: 'View card', onPressed: () {}),
              ],
            ),
          ),
        ),
      );
      for (final (pair, brightness) in [
        (AppThemePalettes.porch, Brightness.dark),
        (plumTheme, Brightness.dark),
        (plumTheme, Brightness.light),
      ]) {
        final palette = brightness == Brightness.dark ? pair.dark : pair.light;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(palettes: pair, brightness: brightness),
            home: content,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          palette.background,
        );
        final panel =
            tester.widget<Container>(find.byKey(const Key('panel'))).decoration
                as BoxDecoration;
        expect(panel.gradient!.colors, [
          palette.surfaceContainer,
          palette.card,
        ]);
        expect(panel.border!.top.color, palette.border);
        Color? ink(String label) =>
            tester.widget<Text>(find.text(label)).style!.color;
        final context = tester.element(find.byKey(const Key('panel')));
        expect(
          stoopDisplay(context).fontFamily,
          Theme.of(context).textTheme.titleLarge!.fontFamily,
        );
        expect(ink('WORLD'), palette.formAccent);
        expect(ink('Singles'), palette.textSecondary);
        for (final label in ['All', 'View card']) {
          expect(ink(label), palette.onAccent);
          final box = tester.widget<DecoratedBox>(
            find
                .ancestor(
                  of: find.text(label),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          expect((box.decoration as BoxDecoration).color, palette.formAccent);
        }
      }
    },
  );

  for (final theme in [AppThemeId.oxygen, AppThemeId.aqua]) {
    for (final mode in Brightness.values) {
      testWidgets(
        '${theme.name} ${mode.name} paints Stoop buttons, filters and fields',
        (tester) async {
          final pair = theme.palettes;
          final p = mode == Brightness.dark ? pair.dark : pair.light;
          final aqua = theme == AppThemeId.aqua;
          var taps = 0;
          var selected = 'all';
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build(palettes: pair, brightness: mode),
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Column(
                    children: [
                      TextField(decoration: stoopInput(context, 'Search')),
                      StoopBrowseTypeChips(
                        type: selected,
                        onSelected: (value) => setState(() => selected = value),
                      ),
                      StoopAmberButton(label: 'Open', onPressed: () => taps++),
                      StoopAmberButton(
                        label: 'Saving',
                        busy: true,
                        onPressed: () => taps++,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          BoxDecoration surface(String label) =>
              tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(
                              of: find.text(label),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          final action = aqua
              ? AquaChrome.actionGradient(p, mode)
              : OxygenChrome.actionGradient(p, mode);
          final selectedFill = aqua
              ? action
              : OxygenChrome.selectionGradient(p, mode);
          final neutral = aqua
              ? AquaChrome.neutralGradient(p, mode)
              : OxygenChrome.panelGradient(p, mode, base: p.surfaceContainer);
          expect(surface('Open').gradient, action);
          expect(
            tester.widget<Text>(find.text('Open')).style!.color,
            aqua ? AquaChrome.jewelInk(p) : p.onAccent,
          );
          expect(surface('All').gradient, selectedFill);
          expect(surface('Groups').gradient, neutral);
          await tester.tap(find.text('Groups'));
          await tester.pump();
          expect(surface('All').gradient, neutral);
          expect(surface('Groups').gradient, selectedFill);
          final field = tester
              .widget<TextField>(find.byType(TextField))
              .decoration!;
          expect(field.fillColor, p.card);
          expect(
            (field.enabledBorder as OutlineInputBorder).borderRadius,
            BorderRadius.circular(aqua ? 20 : 7),
          );
          await tester.tap(find.text('Open'));
          await tester.tap(find.text('Saving'));
          expect(taps, 1);
        },
      );
    }
  }
}
