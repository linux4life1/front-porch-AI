// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/ui/pages/story_reader/story_reader.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/custom_page_flip.dart';

void main() {
  testWidgets('reading controls distinguish preparing, playing, paused and stopped with a bookmark', (tester) async {
    var toggles = 0;
    Future<void> show({bool preparing = false, bool resume = false, bool reading = true}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReadAloudButton(preparing: preparing, resume: resume, isReadingAlong: reading, onReadAloud: () => toggles++, onStop: () {}),
        ),
      ),
    );
    await show(preparing: true);
    expect(find.text('Preparing audio…'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    await show();
    await tester.tap(find.text('Pause'));
    await show(resume: true);
    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    expect(toggles, 2);
    await show(resume: true, reading: false);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
  });
  testWidgets('read along paints only the spoken word on its matching page', (tester) async {
    final word = ValueNotifier<SpokenWord?>((act: 0, scene: 1, start: 15, end: 20));
    addTearDown(word.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: StorySpeechScope(
          notifier: word,
          child: const NarratedText('Rain falls', act: 0, scene: 1, offset: 10, style: TextStyle()),
        ),
      ),
    );
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(span.toPlainText(), 'Rain falls');
    expect(span.children![1].toPlainText(), 'falls');
    expect(span.children![1].style!.backgroundColor, isNotNull);
    word.value = (act: 0, scene: 2, start: 15, end: 20);
    await tester.pump();
    expect(tester.widget<Text>(find.byType(Text)).data, 'Rain falls');
  });
  testWidgets('pagination keeps a long scene intact across line breaks and scaling', (tester) async {
    final text = List.generate(220, (i) => 'Island $i 🌊 海岸').join(' ');
    final project = StoryProject(title: 'Ferry')
      ..acts = [StoryAct(number: 1)]
      ..scenes = {
        0: [StoryScene(number: 1, title: 'The Crossing', location: 'North Pier')],
      }
      ..beats = {
        '0-0': [StoryBeat(number: 1)],
      }
      ..prose = {'0-0-0': BeatProse(final_: text)};
    List<BookPage> layout(double scale) => paginateStory(
      project: project,
      constraints: const BoxConstraints.tightFor(width: 960, height: 690),
      isTwoPageSpread: true,
      viewPadding: EdgeInsets.zero,
      scaler: TextScaler.linear(scale),
    ).where((p) => p.type == BookPageType.prose).toList();
    final normal = layout(1);
    final large = layout(1.5);
    expect(large.length, greaterThan(normal.length));
    final anchor = normal[normal.length ~/ 2];
    final index = locateBookPage(large, anchor);
    expect(large[index].sceneOffset, lessThanOrEqualTo(anchor.sceneOffset));
    expect(large[index + 1].sceneOffset, greaterThan(anchor.sceneOffset));
    for (final pages in [normal, large]) {
      expect(pages.where((p) => p.title.isNotEmpty), hasLength(1));
      expect(pages.map((p) => p.body).join().replaceAll(' ', ''), text.replaceAll(' ', ''));
      for (final p in pages) {
        expect(p.body.runes, isNot(contains(inInclusiveRange(0xd800, 0xdfff))));
      }
    }
  });
  for (final mode in Brightness.values) {
    testWidgets('Slate $mode holds the facing page and cancels a short drag', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(mode == Brightness.dark ? 1440 : 1920, 900);
      addTearDown(tester.view.reset);
      final palettes = AppThemeId.slate.palettes;
      final palette = mode == Brightness.light ? palettes.light : palettes.dark;
      final flip = GlobalKey<CustomPageFlipState>();
      final commits = <int>[];
      var sounds = 0;
      final pages = [
        const BookPage(type: BookPageType.title, title: 'The Last Ferry', body: 'A story of the islands'),
        const BookPage(type: BookPageType.actTitle, title: 'Act 1', subtitle: 'Low Water', body: 'The sound was still.'),
        const BookPage(type: BookPageType.prose, title: 'The Crossing', subtitle: 'North Pier', body: 'The ferry came in on a Tuesday.'),
        const BookPage(type: BookPageType.end, title: 'The End', body: '— The Last Ferry —'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(brightness: mode, palettes: palettes),
          home: BookReaderView(
            scaffoldKey: GlobalKey<ScaffoldState>(),
            flipKey: flip,
            appBar: null,
            endDrawer: const SizedBox(),
            pages: pages,
            isTwoPageSpread: true,
            flipCount: 2,
            currentPage: 0,
            pageLabel: '1-2',
            onPageFlipped: commits.add,
            onFlipStart: () => sounds++,
          ),
        ),
      );
      final book = find.byType(CustomPageFlip);
      expect(tester.widget<Text>(find.text('The Last Ferry')).style!.color, palette.ink);
      final start = tester.getCenter(book);
      final drag = await tester.startGesture(start);
      await drag.moveBy(const Offset(-40, 0));
      await drag.moveBy(const Offset(-120, 0));
      await tester.pump();
      expect(find.text('The Last Ferry'), findsOneWidget);
      expect(find.text('Low Water'), findsOneWidget);
      expect(find.text('The Crossing'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await tester.pumpAndSettle();
      expect(commits, isEmpty);
      expect(sounds, 0);
      flip.currentState!.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('The Last Ferry'), findsOneWidget);
      expect(find.text('The Crossing'), findsOneWidget);
      expect(find.text('Low Water'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('The Last Ferry'), findsNothing);
      flip.currentState!.previousPage();
      await tester.pumpAndSettle();
      expect(commits, [1, 0]);
      expect(sounds, 2);
    });
  }
}
