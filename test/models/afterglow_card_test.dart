// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Per-character Afterglow switch on FrontPorchExtensions. AND-gated with 18+
// and Porch Life Afterglow, read live (afterglow_gate.dart). Missing / null
// must stay ON so every existing card keeps Lust when the install switches
// are on; explicit false is the only off. The card JSON omits the key when
// on, so existing goldens and Stoop cards stay byte-identical.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show afterglowAllowed;
import 'package:front_porch_ai/services/storage/settings/realism_settings.dart';
import 'package:front_porch_ai/services/web/util/realism_extensions_json.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FrontPorchExtensions.afterglowEnabled', () {
    test('missing JSON key reads on and is not written back', () {
      final ext = FrontPorchExtensions.fromJson({
        'realism_engine': {'enabled': true, 'nsfw_cooldown_enabled': false},
      });
      expect(ext.afterglowEnabled, isTrue, reason: 'the retired per-card flag must not turn Lust off');
      expect(ext.toJson()['realism_engine'], isNot(contains('afterglow_enabled')));
    });

    test('explicit false round-trips on the card and through copyWith', () {
      final json = FrontPorchExtensions(afterglowEnabled: false).toJson();
      expect(json['realism_engine']['afterglow_enabled'], isFalse);

      final back = FrontPorchExtensions.fromJson(json);
      expect(back.afterglowEnabled, isFalse);
      expect(back.copyWith().afterglowEnabled, isFalse);
      expect(back.copyWith(afterglowEnabled: true).afterglowEnabled, isTrue);
    });

    test('the phone editor bridge round-trips off and keeps omitted as on', () {
      final off = frontPorchFromFields({'afterglowEnabled': false});
      expect(off.afterglowEnabled, isFalse);
      expect(frontPorchToJson(off)['afterglowEnabled'], isFalse);
      expect(frontPorchFromFields({}).afterglowEnabled, isTrue);
    });
  });

  group('afterglowAllowed', () {
    Future<RealismSettings> settings({required bool adult, required bool afterglow}) async {
      SharedPreferences.setMockInitialValues({});
      final s = RealismSettings();
      s.initializeBase(await SharedPreferences.getInstance(), () {});
      s.load();
      await s.setAdultThemesEnabled(adult);
      await s.setNsfwCooldownDefault(afterglow);
      return s;
    }

    CharacterCard card({required bool on}) => CharacterCard(
      name: 'Gate',
      description: '',
      firstMessage: '',
      frontPorchExtensions: FrontPorchExtensions(afterglowEnabled: on),
    );

    test('needs 18+, Porch Life Afterglow and the card, all three', () async {
      final allOn = await settings(adult: true, afterglow: true);
      expect(afterglowAllowed(allOn, card(on: true)), isTrue);
      expect(afterglowAllowed(allOn, card(on: false)), isFalse);
      expect(afterglowAllowed(allOn, null), isTrue, reason: 'no card: install');

      final noAdult = await settings(adult: false, afterglow: true);
      expect(afterglowAllowed(noAdult, card(on: true)), isFalse);

      final noPorch = await settings(adult: true, afterglow: false);
      expect(afterglowAllowed(noPorch, card(on: true)), isFalse);
    });
  });
}
