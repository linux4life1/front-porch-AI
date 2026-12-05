// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/chat/chat_search_engine.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';

import '../../golden/support/fakes_storage.dart';

({String text, String sender}) msg(String text, {String sender = 'Juniper'}) =>
    (text: text, sender: sender);

List<({int start, int end})> ranges(String text, ChatQuerySpec spec) =>
    chatQueryRanges(text, spec);

void main() {
  group('compileChatQuery', () {
    test(
      'spec shape per query kind: plain, case, glob, literal star, regex, bad, empty', () {
        final plain = compileChatQuery('lantern');
        expect(plain.bad, isFalse);
        expect(plain.needle, 'lantern');
        expect(plain.wordBounded, isFalse);

        final casey = compileChatQuery('Lantern', caseSensitive: true);
        expect(casey.needle, 'Lantern');

        final glob = compileChatQuery('cook*ware');
        expect(glob.needle, isNull);
        expect(glob.wordBounded, isTrue);
        expect(glob.pattern, isNotNull);

        final literalStar = compileChatQuery(r'\*');
        expect(literalStar.needle, '*');
        expect(ranges('a *nod* b', literalStar), [
          (start: 2, end: 3), (start: 6, end: 7),
        ]);

        final regex = compileChatQuery('lantern.*storm', regexMode: true);
        expect(regex.wordBounded, isFalse);
        expect(regex.pattern, isNotNull);

        final bad = compileChatQuery('lantern[', regexMode: true);
        expect(bad.bad, isTrue);

        final empty = compileChatQuery('   ');
        expect(empty.needle, '');
      },
    );
  });

  group('plain matching', () {
    test('overlap-free hits, word boundaries, case, dotted capital I', () {
      final aa = compileChatQuery('aa');
      expect(ranges('aaaa', aa), [(start: 0, end: 2), (start: 2, end: 4)]);
      expect(ranges('aaa', aa), [(start: 0, end: 2)]);

      final lantern = compileChatQuery('lantern');
      expect(
        ranges('A lantern answers. Lantern-light and dogwood.', lantern).length, 2,
      ); // Lantern-light counts, dogwood does not contain it

      final cs = compileChatQuery('Lantern', caseSensitive: true);
      expect(ranges('a lantern lit', cs), isEmpty);
      expect(ranges('a Lantern lit', cs).length, 1);

      final istanbul = compileChatQuery('İstanbul');
      expect(ranges('to İstanbul by train', istanbul), [(start: 3, end: 11)]);
    });
  });

  group('word-anchored glob', () {
    test('leading, trailing and middle stars, unicode letters', () {
      final dog = compileChatQuery('*dog');
      expect(ranges('a bulldog and a dog.', dog).length, 2);
      expect(ranges('the dogs and dogwood', dog), isEmpty);

      final cook = compileChatQuery('cook*');
      expect(ranges('cookware and cooking and cook.', cook).length, 3);
      expect(ranges('undercook it', cook), isEmpty);

      final middle = compileChatQuery('cook*ware');
      expect(ranges('pure cookware', middle).length, 1);
      expect(ranges('cooking ware', middle), isEmpty);

      final caf = compileChatQuery('caf*e');
      expect(ranges('pure caféine', caf).length, 1); // star crosses é·i·n
      expect(ranges('café au lait', caf), isEmpty); // é is not e
      expect(ranges('caf éine', caf), isEmpty); // star stops at the space
    });
  });

  group('regex mode', () {
    test('span crosses spaces; alternation matches each arm', () {
      final spec = compileChatQuery('lantern.*storm', regexMode: true);
      final hits = ranges('a lantern answers a storm.', spec);
      expect(hits.length, 1);
      expect(
        'a lantern answers a storm.'.substring(
          hits.first.start, hits.first.end,
        ), 'lantern answers a storm',
      );

      final alt = compileChatQuery('lantern|Biscuit', regexMode: true);
      expect(ranges('a lantern and Biscuit', alt).length, 2);
    });
  });

  group('scanTranscript', () {
    test('regions, order, invisible markdown and the 999 cap', () {
      expect(
        scanTranscript([msg('a lantern')], compileChatQuery('  ')), isEmpty,
      );

      final msgs = [
        msg('lantern one\nlantern two'), msg('Biscuit the lantern', sender: 'Biscuit'),
      ];
      final r = scanTranscript(msgs, compileChatQuery('lantern'));
      expect(r.length, 3);
      expect(r.map((h) => h.messageIndex), [0, 0, 1]);
      expect(r[0].startInRegion, 0);
      expect(r[1].startInRegion, 'lantern one\n'.length);
      expect(r[2].region, findRegionBody);

      final sender = scanTranscript([
        msg('quiet night', sender: 'Juniper'),
      ], compileChatQuery('juniper'));
      expect(sender.length, 1);
      expect(sender.first.region, findRegionSender);
      expect(sender.first.startInRegion, 0);

      expect(
        scanTranscript([
          msg('![lantern photo](https://x.io/l.png) no match here'),
        ], compileChatQuery('lantern')), isEmpty,
      );

      final big = List.generate(600, (i) => msg('lantern ${i}a lantern'));
      final capped = scanTranscript(big, compileChatQuery('lantern'));
      expect(capped.length, 999);
      // capped flag lives on the service outcome; scan length proves the cap
    });
  });

  group('scanTranscriptBounded', () {
    test(
      'same hits as the in-place scan, globs word-anchored there too', () async {
        final hits = await scanTranscriptBounded(
          [msg('lantern one'), msg('a storm and a lantern')], 'lantern|storm', regexMode: true, caseSensitive: false,
        );
        expect(hits!.map((h) => (h.messageIndex, h.startInRegion)), [
          (0, 0), (1, 2), (1, 14),
        ]);

        final globHits = await scanTranscriptBounded(
          [msg('a bulldog and a dogwood')], '*dog', regexMode: false, caseSensitive: false,
        );
        expect(globHits!.map((h) => h.startInRegion), [2]);
      },
    );

    test('a runaway pattern times out instead of hanging', () async {
      final watch = Stopwatch()..start();
      final hits = await scanTranscriptBounded(
        [msg('${'a' * 40}b')], r'(a+)+$', regexMode: true, caseSensitive: false, timeout: const Duration(milliseconds: 300),
      );
      expect(hits, isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });

  // Bubbles paint the engine's ranges. Re-matching per quote/action/plain
  // leaf lit `^.` at the start of every leaf and could not light a hit
  // that crosses from an action into dialogue at all.
  group('bubble paints engine ranges', () {
    const body =
        '*He sets the lantern down.* "The storm is coming," he says. ' 'The lantern swings.';

    Future<List<TextSpan>> marksFor(
      WidgetTester tester, String query, {
      int active = 0,
    }) async {
      final hits = scanTranscript([
        msg(body),
      ], compileChatQuery(query, regexMode: true));
      final inBody = hits.where((h) => h.region == findRegionBody).toList();
      final state = FindLeafState.byMessage(hits, inBody[active])[0];
      await tester.pumpWidget(
        ChangeNotifierProvider<StorageService>.value(
          value: FakeStorageService(), child: MaterialApp(
            home: Scaffold(
              body: StyledChatMessage(text: body, isUser: false, find: state),
            ),
          ),
        ),
      );
      final marks = <TextSpan>[];
      for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
        rt.text.visitChildren((span) {
          if (span is TextSpan && span.style?.backgroundColor != null) {
            marks.add(span);
          }
          return true;
        });
      }
      return marks;
    }

    bool isActive(TextSpan s) => s.style?.fontWeight == FontWeight.w600;

    testWidgets('anchored hit, action-to-dialogue hit and active selection', (
      tester,
    ) async {
      final anchored = await marksFor(tester, '^.');
      expect(anchored.map((m) => m.text), ['*']);
      expect(isActive(anchored.single), isTrue);

      final crossing = await marksFor(tester, 'lantern.*storm');
      expect(crossing.map((m) => m.text).join(), 'lantern down.* "The storm');
      expect(crossing.every(isActive), isTrue);

      final active = await marksFor(tester, 'lantern', active: 1);
      expect(active.length, 2);
      expect(active.map(isActive), [false, true]);
    });
  });

  testWidgets('a narrow find bar wraps its controls instead of crushing the '
      'field', (tester) async {
    final controller = ChatFindController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220, child: ChatFindBar(controller: controller),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TextField)).width, greaterThan(150));

    // Narrower still, with the mode chip showing: it wraps too.
    controller.regexOn = true;
    controller.text.text = 'lantern';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 60, child: ChatFindBar(controller: controller),
            ),
          ),
        ),
      ),
    );
    expect(find.text('.* regex'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
