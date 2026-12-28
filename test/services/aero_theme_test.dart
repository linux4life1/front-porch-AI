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
  test('Aero is optional, persisted and independent of ambient effects', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await reload();
    expect(a.theme, AppThemeId.porch);
    expect(a.ambientScene, AmbientScene.off);
    expect(AppThemeId.values.length, 9);
    await a.setTheme(AppThemeId.aero);
    expect(a.ambientScene, AmbientScene.off);
    await a.setMode(AppThemeMode.light);
    await a.setAccentOverride(const Color(0xFFA78BFA));
    await a.setAmbientScene(AmbientScene.tint);
    final b = await reload();
    expect(b.theme, AppThemeId.fromKey('aero'));
    expect(b.mode, AppThemeMode.light);
    expect(b.accentOverride, const Color(0xFFA78BFA));
    expect(b.resolvedPalettes().chrome, AppChrome.aero);
    expect(b.ambientScene, AmbientScene.tint);
    await b.setTheme(AppThemeId.evergreen);
    final c = await reload();
    expect(c.resolvedPalettes().chrome, AppChrome.flat);
    expect(c.ambientScene, AmbientScene.tint);
  });
  test('same static gradient tokens and ninth gallery entry serve both modes', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await reload();
    await a.setTheme(AppThemeId.aero);
    final wire = webThemeWire(a);
    final gallery = themeGalleryWire(a);
    expect(gallery.length, 9);
    expect(gallery.last['key'], 'aero');
    expect(wire['chrome'], 'aero');
    expect(AeroChrome.panelGradient(a.resolvedPalettes().dark, Brightness.dark).colors.first.a, lessThan(1));
    for (final mode in Brightness.values) {
      final map = wire[mode.name] as Map<String, String>;
      final p = mode == Brightness.dark ? a.resolvedPalettes().dark : a.resolvedPalettes().light;
      final tokens = WebThemeTokens.aero(p, mode);
      expect(map, containsPair('aero-card', tokens['aero-card']));
      expect(map, containsPair('chat-user-text', WebThemeTokens.css(p.chat.userText)));
      expect(map, containsPair('chat-ai-text', WebThemeTokens.css(p.chat.aiText)));
      expect(contrastRatio(p.chat.userText, p.chat.userBubble), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(p.chat.aiText, p.chat.aiBubble), greaterThanOrEqualTo(4.5));
      expect(gallery.last[mode.name], containsPair('aero-skyline', tokens['aero-skyline']));
      final skyline = Uri.decodeComponent(map['aero-skyline']!);
      expect(skyline, contains('<rect'));
      expect(skyline, isNot(contains('<animate')));
      expect(skyline, contains('feGaussianBlur'));
      expect(skyline, isNot(contains('<animateTransform')));
    }
    await a.setTheme(AppThemeId.porch);
    expect(webThemeWire(a).containsKey('chrome'), isFalse);
    expect(webThemeWire(a)['dark'], isNot(contains('aero-card')));
  });
  test('primary and accent ink read across composited glass and button sheen', () {
    final base = AppThemeId.aero.palettes;
    for (final mode in Brightness.values) {
      final p = mode == Brightness.dark ? base.dark : base.light;
      for (final role in [p.card, p.surface, p.surfaceContainer]) {
        expect(AeroChrome.panelGradient(p, mode, base: role).colors.first.a, lessThan(.65), reason: 'default Aero should visibly show the backdrop');
      }
    }
    for (final palettes in [base, withCustomAccent(base, const Color(0xFFA78BFA)), withCustomAccent(base, const Color(0xFF737373))]) {
      for (final mode in Brightness.values) {
        final p = mode == Brightness.dark ? palettes.dark : palettes.light;
        for (final role in [p.card, p.surface, p.surfaceContainer]) {
          for (final fill in AeroChrome.panelGradient(p, mode, base: role).colors) {
            for (final ground in AeroChrome.glassGrounds(p, mode)) {
              final composited = Color.alphaBlend(fill, ground);
              expect(contrastRatio(p.textPrimary, composited), greaterThanOrEqualTo(4.5));
              expect(contrastRatio(p.textSecondary, composited), greaterThanOrEqualTo(4.5));
              expect(contrastRatio(p.textTertiary, composited), greaterThanOrEqualTo(4.5));
              expect(contrastRatio(p.amber, composited), greaterThanOrEqualTo(4.5));
            }
          }
        }
        for (final overlay in AeroChrome.actionSheen(p, mode).colors) {
          expect(contrastRatio(p.onAccent, Color.alphaBlend(overlay, p.amber)), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });
}
