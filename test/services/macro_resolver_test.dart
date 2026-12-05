import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';

void main() {
  group('MacroResolver', () {
    late MacroResolver resolver;
    late MacroContext ctx;

    setUp(() {
      resolver = MacroResolver();
      ctx = const MacroContext(userName: 'Alex', characterName: 'Luna');
    });

    test(
      'the built-in names resolve, case-insensitively, and unknown ones pass through', () {
        expect(resolver.resolve('{{char}} is here', ctx), 'Luna is here');
        expect(resolver.resolve('{{user}} says hi', ctx), 'Alex says hi');
        // Legacy angle-bracket syntax still resolves.
        expect(resolver.resolve('<char> is here', ctx), 'Luna is here');
        expect(resolver.resolve('<user> says hi', ctx), 'Alex says hi');

        expect(
          resolver.resolve('{{CHAR}} {{User}} {{char}} {{user}}', ctx), 'Luna Alex Luna Alex',
        );
        expect(resolver.resolve('{{unknown}} here', ctx), '{{unknown}} here');
        expect(
          resolver.resolve('{{char}} {{unknown}} {{user}}', ctx), 'Luna {{unknown}} Alex',
        );
        expect(resolver.resolve('{{char}} and {{char}}', ctx), 'Luna and Luna');

        expect(resolver.resolve('', ctx), '');
        expect(resolver.resolve('plain text', ctx), 'plain text');
      },
    );

    test('a registered macro sees its args', () {
      resolver.register('greet', (args, ctx) => 'Hello ${ctx.userName}!');
      expect(resolver.resolve('{{greet}}', ctx), 'Hello Alex!');

      resolver.register('repeat', (args, ctx) => args.join(','));
      expect(resolver.resolve('{{repeat::a::b::c}}', ctx), 'a,b,c');
    });

    test('{{char}} is per member while {{user}} is shared across a group', () {
      final aliceCtx = MacroContext(userName: 'User', characterName: 'Alice');
      final bobCtx = MacroContext(userName: 'User', characterName: 'Bob');
      expect(
        resolver.resolve('{{char}} is a cat.', aliceCtx), 'Alice is a cat.',
      );
      expect(resolver.resolve('{{char}} is a dog.', bobCtx), 'Bob is a dog.');

      final ctx1 = MacroContext(userName: 'Player1', characterName: 'Alice');
      final ctx2 = MacroContext(userName: 'Player1', characterName: 'Bob');
      expect(
        resolver.resolve('{{user}} talks to {{char}}', ctx1), 'Player1 talks to Alice',
      );
      expect(
        resolver.resolve('{{user}} talks to {{char}}', ctx2), 'Player1 talks to Bob',
      );
    });

    test('a backslash escape yields a literal and a comment is stripped', () {
      expect(resolver.resolve('\\{{char}}', ctx), '{{char}}');
      expect(
        resolver.resolve('Hello \\{{char}} world', ctx), 'Hello {{char}} world',
      );
      expect(resolver.resolve('{{// note}}', ctx), '');
      expect(
        resolver.resolve('before {{// note}} after', ctx),
        'before  after',
      );
      // Escape, unknown and newline interacting in one text.
      expect(
        resolver.resolve('\\{{char}} {{unknown}} {{newline}}', ctx), '{{char}} {{unknown}} \n',
      );
    });

    test(
      'newline, space and noop emit what they claim, clamped at the floor', () {
        expect(resolver.resolve('a{{newline}}b', ctx), 'a\nb');
        expect(resolver.resolve('a{{newline::3}}b', ctx), 'a\n\n\nb');
        // Zero would emit nothing, so it clamps to one.
        expect(resolver.resolve('{{newline::0}}', ctx), '\n');

        expect(resolver.resolve('a{{space}}b', ctx), 'a b');
        expect(resolver.resolve('a{{space::4}}b', ctx), 'a    b');

        expect(resolver.resolve('a{{noop}}b', ctx), 'ab');
      },
    );

    test('{{random}} only ever returns one of the options it was given', () {
      for (var i = 0; i < 100; i++) {
        expect([
          'a', 'b', 'c',
        ], contains(resolver.resolve('{{random::a::b::c}}', ctx)));
      }
      for (var i = 0; i < 10; i++) {
        expect(resolver.resolve('{{random::single}}', ctx), 'single');
      }
      expect(resolver.resolve('{{random}}', ctx), '');
    });

    test('{{pick}} is stable within a context and varies across them', () {
      final pCtx = MacroContext(
        userName: 'U', characterName: 'C', chatId: 'chat1', characterId: 'char1',
      );
      // Same context, two calls: the same value.
      final r1 = resolver.resolve('{{pick::a::b::c}}', pCtx);
      final r2 = resolver.resolve('{{pick::a::b::c}}', pCtx);
      expect(r1, r2);
      // An omitted section and an explicit empty one agree.
      expect(
        resolver.resolve('{{pick::a::b::c}}', pCtx), resolver.resolve('{{pick::a::b::c}}', pCtx, section: ''),
      );

      // Many picks inside one resolve() advance a counter, so values vary.
      final parts = resolver
          .resolve('{{pick::a::b::c}} ' * 99, pCtx) .trim() .split(' ');
      expect(parts.toSet().length, greaterThan(1));

      // Across 300 distinct contexts every option shows up.
      final results = <String>{};
      for (var i = 0; i < 300; i++) {
        results.add(
          resolver.resolve(
            '{{pick::a::b::c}}', MacroContext(
              userName: 'U', characterName: 'C', chatId: 'id$i', characterId: 'char$i',
            ),
          ),
        );
      }
      for (final opt in ['a', 'b', 'c']) {
        expect(results, contains(opt));
      }

      // Different sections at the same position draw differently.
      final bySection = <String>{};
      for (int i = 0; i < 100; i++) {
        bySection.add(
          resolver.resolve('{{pick::a::b::c::d::e::f}}', pCtx, section: 's$i'),
        );
      }
      expect(bySection.length, greaterThan(1));
    });

    test('{{roll}} stays inside the range its expression describes', () {
      for (var i = 0; i < 50; i++) {
        expect(
          int.parse(resolver.resolve('{{roll::1d20}}', ctx)), inInclusiveRange(1, 20),
        );
      }
      for (var i = 0; i < 50; i++) {
        expect(
          int.parse(resolver.resolve('{{roll::2d6+3}}', ctx)), inInclusiveRange(5, 15),
        );
      }
      // A malformed expression is left alone rather than guessed at.
      expect(resolver.resolve('{{roll::bad}}', ctx), '{{roll::bad}}');
    });

    test(
      'the single-colon and comma-list forms match the double-colon ones', () {
        for (var i = 0; i < 20; i++) {
          expect([
            'sunny', 'rainy', 'foggy',
          ], contains(resolver.resolve('{{random:sunny,rainy,foggy}}', ctx)));
        }
        // A backslash-escaped comma keeps one option containing a comma.
        expect(resolver.resolve(r'{{random:a\,b}}', ctx), 'a,b');

        const pCtx = MacroContext(
          userName: 'Alex', characterName: 'Luna', chatId: 'chat-1', characterId: 'char-1',
        );
        final r1 = resolver.resolve('{{pick:a,b,c}}', pCtx);
        expect(r1, resolver.resolve('{{pick:a,b,c}}', pCtx));
        expect(['a', 'b', 'c'], contains(r1));

        // The roll shorthands: d6, a bare number, and the space form.
        for (var i = 0; i < 30; i++) {
          expect(
            int.parse(resolver.resolve('{{roll:d6}}', ctx)), inInclusiveRange(1, 6),
          );
        }
        for (var i = 0; i < 30; i++) {
          expect(
            int.parse(resolver.resolve('{{roll:6}}', ctx)), inInclusiveRange(1, 6),
          );
        }
        for (var i = 0; i < 30; i++) {
          expect(
            int.parse(resolver.resolve('{{roll d20}}', ctx)), inInclusiveRange(1, 20),
          );
        }
      },
    );

    test('var macros pass through untouched when no store is attached', () {
      expect(
        resolver.resolve('{{setvar:mood:happy}}', ctx), '{{setvar:mood:happy}}',
      );
      expect(resolver.resolve('{{getvar::mood}}', ctx), '{{getvar::mood}}');
    });

    MacroContext varCtx(Map<String, String> local, Map<String, String> global) {
      return MacroContext(
        userName: 'Alex', characterName: 'Luna', getLocalVar: (n) => local[n], setLocalVar: (n, v) => local[n] = v, getGlobalVar: (n) => global[n], setGlobalVar: (n, v) => global[n] = v,
      );
    }

    test('the variable macros read, write and arithmetic on the store', () {
      final local = <String, String>{};
      final c = varCtx(local, {});
      // Both the :: and the single-colon form write the same key.
      expect(resolver.resolve('{{setvar::mood::happy}}', c), '');
      expect(local['mood'], 'happy');
      expect(resolver.resolve('{{getvar::mood}}', c), 'happy');
      expect(resolver.resolve('{{setvar:mood:grim}}', c), '');
      expect(resolver.resolve('{{getvar::mood}}', c), 'grim');
      expect(resolver.resolve('{{getvar::missing}}', c), '');

      // A write and a read in one text resolve in order.
      expect(
        resolver.resolve(
          '{{setvar::x::7}}Value is {{getvar::x}}', varCtx({}, {}),
        ), 'Value is 7',
      );

      // addvar adds numbers and concatenates strings.
      final nums = <String, String>{'gold': '10', 'title': 'Lady'};
      final nc = varCtx(nums, {});
      resolver.resolve('{{addvar::gold::5}}', nc);
      expect(nums['gold'], '15');
      resolver.resolve('{{addvar::title:: of the Vale}}', nc);
      expect(nums['title'], 'Lady of the Vale');

      // incvar/decvar report the new value and leave the store behind it.
      final counts = <String, String>{'count': '2'};
      final cc = varCtx(counts, {});
      expect(resolver.resolve('{{incvar::count}}', cc), '3');
      expect(resolver.resolve('{{decvar::count}}', cc), '2');
      expect(counts['count'], '2');

      // The global twins touch the global store only.
      final gLocal = <String, String>{};
      final gGlobal = <String, String>{};
      final gc = varCtx(gLocal, gGlobal);
      resolver.resolve('{{setglobalvar::theme::ash}}', gc);
      expect(gGlobal['theme'], 'ash');
      expect(gLocal, isEmpty);
      expect(resolver.resolve('{{getglobalvar::theme}}', gc), 'ash');
    });

    test(
      'the chat-context macros read the message, persona and roster fields', () {
        const c = MacroContext(
          userName: 'Alex', characterName: 'Luna', description: 'A keeper of lighthouses.', personality: 'Stoic.', scenario: 'A stormy night.', userPersona: 'A wandering sailor.',
          lastMessage: 'The lamp flickers.', lastUserMessage: 'Is anyone there?', lastCharMessage: 'The lamp flickers.', idleDuration: Duration(minutes: 5),
        );
        expect(resolver.resolve('{{lastMessage}}', c), 'The lamp flickers.');
        expect(resolver.resolve('{{lastUserMessage}}', c), 'Is anyone there?');
        expect(
          resolver.resolve('{{lastCharMessage}}', c), 'The lamp flickers.',
        );
        expect(resolver.resolve('{{idle_duration}}', c), '5 minutes');
        expect(resolver.resolve('{{idleDuration}}', c), '5 minutes');
        expect(
          resolver.resolve('{{description}}', c), 'A keeper of lighthouses.',
        );
        expect(resolver.resolve('{{personality}}', c), 'Stoic.');
        expect(resolver.resolve('{{scenario}}', c), 'A stormy night.');
        expect(resolver.resolve('{{persona}}', c), 'A wandering sailor.');

        // Without the data the macro is left in place.
        expect(resolver.resolve('{{lastMessage}}', ctx), '{{lastMessage}}');
        expect(resolver.resolve('{{idle_duration}}', ctx), '{{idle_duration}}');
        expect(resolver.resolve('{{description}}', ctx), '{{description}}');
      },
    );

    test('the roster macros list the group and fall back to 1:1', () {
      const g = MacroContext(
        userName: 'Alex', characterName: 'Luna', groupMemberNames: ['Luna', 'Kai', 'Mara'],
      );
      expect(resolver.resolve('{{group}}', g), 'Luna, Kai, Mara');
      expect(resolver.resolve('{{groupNotMuted}}', g), 'Luna, Kai, Mara');
      expect(resolver.resolve('{{notChar}}', g), 'Kai, Mara');
      expect(resolver.resolve('{{charIfNotGroup}}', g), '');
      // 1:1 fallbacks
      expect(resolver.resolve('{{group}}', ctx), 'Luna');
      expect(resolver.resolve('{{charIfNotGroup}}', ctx), 'Luna');
    });

    test(
      'the clock and date macros format, and the utilities rewrite text', () {
        // {{time::UTC+2}} and the legacy {{time_UTC+2}} both format.
        expect(
          resolver.resolve('{{time::UTC+2}}', ctx), matches(RegExp(r'^\d{2}:\d{2}$')),
        );
        expect(
          resolver.resolve('{{time_UTC+2}}', ctx), matches(RegExp(r'^\d{2}:\d{2}$')),
        );
        expect(
          resolver.resolve('{{time}}', ctx), matches(RegExp(r'^\d{2}:\d{2}$')),
        );
        expect(
          resolver.resolve('{{date}}', ctx), matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
        );
        expect(
          resolver.resolve('{{isotime}}', ctx), matches(RegExp(r'^\d{2}:\d{2}:\d{2}$')),
        );
        expect(
          resolver.resolve('{{isodate}}', ctx), matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
        );
        expect(
          resolver.resolve('{{datetimeformat::DD.MM.YYYY}}', ctx), matches(RegExp(r'^\d{2}\.\d{2}\.\d{4}$')),
        );

        const days = [
          'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
        ];
        expect(days, contains(resolver.resolve('{{weekday}}', ctx)));

        expect(
          resolver.resolve(
            '{{timeDiff::2026-07-05T10:00:00::2026-07-05T07:00:00}}', ctx,
          ), '3 hours',
        );

        expect(resolver.resolve('above\n{{trim}}\nbelow', ctx), 'abovebelow');
        expect(resolver.resolve('{{reverse::abc}}', ctx), 'cba');
        expect(resolver.resolve('say {{banned::word}} it', ctx), 'say  it');
      },
    );
  });
}
