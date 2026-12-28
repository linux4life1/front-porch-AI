// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage/settings/appearance_settings.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings_theme.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

Future<AppearanceSettings> reload() async {
  final a = AppearanceSettings()..initializeBase(await SharedPreferences.getInstance(), () {});
  a.load();
  return a;
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Aqua is tenth, optional and preserves user choices and atmosphere', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await reload();
    expect(a.theme, AppThemeId.porch);
    expect(AppThemeId.values.length, 10);
    expect(AppThemeId.values[8], AppThemeId.aero);
    expect(AppThemeId.values[9], AppThemeId.aqua);
    await a.setMode(AppThemeMode.system);
    await a.setAccentOverride(const Color(0xFFA78BFA));
    await a.setFont(UiFont.atkinson);
    await a.setCorners(UiCorners.round);
    await a.setAmbientScene(AmbientScene.tint);
    await a.setTheme(AppThemeId.aqua);
    final b = await reload();
    expect(b.theme, AppThemeId.fromKey('aqua'));
    expect(b.mode, AppThemeMode.system);
    expect(b.accentOverride, const Color(0xFFA78BFA));
    expect(b.font, UiFont.atkinson);
    expect(b.corners, UiCorners.round);
    expect(b.ambientScene, AmbientScene.tint);
    expect(b.resolvedPalettes().chrome, AppChrome.aqua);
    await b.setTheme(AppThemeId.aero);
    expect((await reload()).resolvedPalettes().chrome, AppChrome.aero);
  });
  test('Aqua wire shares compact opaque chrome/ink in both modes without skyline or motion', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await reload();
    await a.setTheme(AppThemeId.aqua);
    final wire = webThemeWire(a);
    final gallery = themeGalleryWire(a);
    expect(wire['chrome'], 'aqua');
    expect(gallery.last['key'], 'aqua');
    for (final mode in Brightness.values) {
      final p = mode == Brightness.dark ? a.resolvedPalettes().dark : a.resolvedPalettes().light;
      final map = wire[mode.name] as Map<String, String>;
      final tokens = WebThemeTokens.aqua(p, mode);
      expect(map, containsPair('aqua-card', tokens['aqua-card']));
      expect(map, containsPair('aqua-stripes', tokens['aqua-stripes']));
      expect(map['aqua-stripes'], contains('repeating-linear-gradient'));
      expect(map, isNot(contains('aero-skyline')));
      expect(map['aqua-sky'], isNot(contains('url(')));
      expect(map, containsPair('aqua-jewel-ink', WebThemeTokens.css(AquaChrome.jewelInk(p))));
      expect(map, containsPair('chat-user-text', WebThemeTokens.css(p.chat.userText)));
      expect(map, containsPair('chat-ai-text', WebThemeTokens.css(p.chat.aiText)));
      expect(gallery.last[mode.name], containsPair('aqua-action', tokens['aqua-action']));
    }
    await a.setTheme(AppThemeId.porch);
    expect(webThemeWire(a).containsKey('chrome'), isFalse);
  });
  test('opaque pearl cards and glossy blue actions retain readable foregrounds', () {
    final base = AppThemeId.aqua.palettes;
    for (final palettes in [base, withCustomAccent(base, const Color(0xFFA78BFA)), withCustomAccent(base, const Color(0xFF737373))]) {
      for (final mode in Brightness.values) {
        final p = mode == Brightness.dark ? palettes.dark : palettes.light;
        for (final role in [p.card, p.surface, p.surfaceContainer]) {
          for (final fill in AquaChrome.panelGradient(p, mode, base: role).colors) {
            expect(fill.a, 1.0);
            for (final ink in [p.textPrimary, p.textSecondary, p.textTertiary, p.amber]) {
              expect(contrastRatio(ink, fill), greaterThanOrEqualTo(4.5));
            }
          }
        }
        for (final ground in [...AquaChrome.skyGradient(p, mode).colors, ...AquaChrome.metalGradient(p, mode, base: p.surface).colors]) {
          final striped = Color.alphaBlend(AquaChrome.stripeInk(p, mode), ground);
          for (final ink in [p.textPrimary, p.textSecondary, p.textTertiary, p.amber]) {
            expect(contrastRatio(ink, striped), greaterThanOrEqualTo(4.5));
          }
        }
        for (final fill in AquaChrome.actionGradient(p, mode).colors) {
          expect(contrastRatio(AquaChrome.jewelInk(p), fill), greaterThanOrEqualTo(4.5));
        }
        expect(contrastRatio(p.chat.userText, p.chat.userBubble), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(p.chat.aiText, p.chat.aiBubble), greaterThanOrEqualTo(4.5));
      }
    }
  });
}
