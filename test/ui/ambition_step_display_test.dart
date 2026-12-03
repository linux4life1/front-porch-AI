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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/ambitions_row.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/story_tools/objective_task_row.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_identity_sections.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 320, child: child)),
);

void main() {
  group('AmbitionsRow — the active step (v46)', () {
    testWidgets('shows the open quest under the ambition it climbs', (tester) async {
      await tester.pumpWidget(
        host(
          const AmbitionsRow(
            ambitions: [(text: 'open her own bakery', progress: 40)],
            steps: {'open her own bakery': 'sign the lease'},
          ),
        ),
      );

      expect(find.text('open her own bakery'), findsOneWidget);
      expect(find.text('↳ sign the lease'), findsOneWidget);
    });

    testWidgets('an ambition with no open quest shows no step line', (tester) async {
      await tester.pumpWidget(host(const AmbitionsRow(ambitions: [(text: 'open her own bakery', progress: 40)])));

      expect(find.text('open her own bakery'), findsOneWidget);
      expect(find.textContaining('↳'), findsNothing);
    });

    testWidgets('only the ambition being worked on gets a step', (tester) async {
      await tester.pumpWidget(
        host(
          const AmbitionsRow(
            ambitions: [(text: 'open her own bakery', progress: 40), (text: 'mend things at home', progress: 10)],
            steps: {'open her own bakery': 'sign the lease'},
          ),
        ),
      );

      expect(find.text('↳ sign the lease'), findsOneWidget);
      expect(find.textContaining('↳'), findsOneWidget);
    });
  });

  group('AmbitionServedChip — which mountain a quest climbs', () {
    testWidgets('renders the tagged ambition', (tester) async {
      await tester.pumpWidget(host(const AmbitionServedChip(servedAmbition: 'open her own bakery')));
      expect(find.text('open her own bakery'), findsOneWidget);
    });

    testWidgets('an untagged quest renders nothing at all', (tester) async {
      await tester.pumpWidget(host(const AmbitionServedChip(servedAmbition: null)));
      expect(find.byType(Tooltip), findsNothing);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('a blank tag is treated as untagged, not as an empty chip', (tester) async {
      await tester.pumpWidget(host(const AmbitionServedChip(servedAmbition: '   ')));
      expect(find.byType(Text), findsNothing);
    });
  });

  group('stoopAmbitionsSection — untrusted card JSON', () {
    testWidgets('renders the authored ambitions', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (c) => stoopAmbitionsSection(c, const {
              'ambitions': ['open her own bakery', 'mend things at home'],
            }),
          ),
        ),
      );
      expect(find.textContaining('Ambitions (2)'), findsOneWidget);

      await tester.tap(find.textContaining('Ambitions (2)'));
      await tester.pumpAndSettle();
      expect(find.text('open her own bakery'), findsOneWidget);
      expect(find.text('mend things at home'), findsOneWidget);
    });

    testWidgets('shown even when the realism engine is off on the card', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (c) => stoopAmbitionsSection(c, const {
              'enabled': false,
              'ambitions': ['open her own bakery'],
            }),
          ),
        ),
      );
      expect(find.textContaining('Ambitions (1)'), findsOneWidget);

      await tester.tap(find.textContaining('Ambitions (1)'));
      await tester.pumpAndSettle();
      expect(find.text('open her own bakery'), findsOneWidget);
    });

    testWidgets('a malformed ambitions value renders nothing, never throws', (tester) async {
      for (final junk in <Object>[
        'open her own bakery', // a bare string, not a list
        42,
        {'a': 1}, // an object
      ]) {
        await tester.pumpWidget(host(Builder(builder: (c) => stoopAmbitionsSection(c, {'ambitions': junk}))));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('absent, empty and blank-only all render nothing', (tester) async {
      for (final re in <Map<String, dynamic>>[
        const {},
        const {'ambitions': []},
        const {
          'ambitions': ['', '   '],
        },
        const {
          'ambitions': [1, null],
        },
      ]) {
        await tester.pumpWidget(host(Builder(builder: (c) => stoopAmbitionsSection(c, re))));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Ambitions'), findsNothing);
      }
    });
  });

  group('stoopPreferencesSection', () {
    testWidgets('renders both sides, counted together', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (c) => stoopPreferencesSection(c, const {
              'likes': ['thunderstorms', 'being read to'],
              'dislikes': ['being interrupted'],
            }),
          ),
        ),
      );
      expect(find.textContaining('Likes & Dislikes (3)'), findsOneWidget);

      await tester.tap(find.textContaining('Likes & Dislikes (3)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('DRAWN TO'), findsOneWidget);
      expect(find.textContaining('PUT OFF BY'), findsOneWidget);
      expect(find.text('thunderstorms'), findsOneWidget);
      expect(find.text('being interrupted'), findsOneWidget);
    });

    testWidgets('one side only omits the other sub-label', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (c) => stoopPreferencesSection(c, const {
              'likes': ['thunderstorms'],
            }),
          ),
        ),
      );
      await tester.tap(find.textContaining('Likes & Dislikes (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('PUT OFF BY'), findsNothing);
    });

    testWidgets('the 18+ pair never reaches the public card page', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (c) => stoopPreferencesSection(c, const {
              'likes': ['thunderstorms'],
              'intimate_preferences': {
                'into': ['slow mornings'],
                'not_into': ['an audience'],
              },
            }),
          ),
        ),
      );
      await tester.tap(find.textContaining('Likes & Dislikes'));
      await tester.pumpAndSettle();
      expect(find.text('thunderstorms'), findsOneWidget);
      expect(find.textContaining('slow mornings'), findsNothing);
      expect(find.textContaining('an audience'), findsNothing);
    });

    testWidgets('malformed or absent renders nothing, never throws', (tester) async {
      for (final re in <Map<String, dynamic>>[
        const {},
        const {'likes': 'thunderstorms', 'dislikes': 7},
        const {'likes': [], 'dislikes': []},
      ]) {
        await tester.pumpWidget(host(Builder(builder: (c) => stoopPreferencesSection(c, re))));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Likes & Dislikes'), findsNothing);
      }
    });
  });
}
