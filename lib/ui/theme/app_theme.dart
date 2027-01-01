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

import 'app_corners.dart';
import 'app_palette.dart';
import 'aero_chrome.dart';
import 'aqua_chrome.dart';
import 'oxygen_chrome.dart';
import 'appearance_options.dart';

class AppTheme {
  AppTheme._();

  static final Map<(AppThemePalettes, Brightness, UiFont, UiCorners), ThemeData> _cache = {};

  static ThemeData build({
    AppThemePalettes palettes = AppThemePalettes.porch,
    required Brightness brightness,
    UiFont font = UiFont.inter,
    UiCorners corners = UiCorners.standard,
  }) => _cache.putIfAbsent((palettes, brightness, font, corners), () => _build(palettes, brightness, font, corners));

  static final TextTheme _baseTextTheme = () {
    final fallback = ThemeData.fallback();
    return ThemeData.localize(fallback, fallback.typography.geometryThemeFor(ScriptCategory.englishLike)).textTheme;
  }();

  static ThemeData _build(AppThemePalettes palettes, Brightness brightness, UiFont font, UiCorners corners) {
    final isDark = brightness == Brightness.dark;
    final palette = isDark ? palettes.dark : palettes.light;
    final shapes = _CornerShapes.of(corners);
    ButtonStyle? chromeButton(ButtonStyle? original) {
      if (palettes.chrome == AppChrome.flat) return original;
      final base = original ?? const ButtonStyle();
      if (palettes.chrome == AppChrome.aqua) {
        return base.copyWith(
          shape: base.shape ?? WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(22 * corners.scale))),
          backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? null : AquaChrome.jewelFill(palette)),
          foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? null : AquaChrome.jewelInk(palette)),
          // Flutter's backgroundBuilder is the entire clipped Material button,
          // unlike foregroundBuilder which covers only the inset label.
          backgroundBuilder: (context, states, child) => states.contains(WidgetState.disabled)
              ? child ?? const SizedBox.shrink()
              : DecoratedBox(decoration: BoxDecoration(gradient: AquaChrome.actionSheen(palette, brightness)), child: child),
        );
      }
      if (palettes.chrome == AppChrome.oxygen) {
        return base.copyWith(
          shape: base.shape ?? WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(7 * corners.scale))),
          backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? null : palette.amber),
          foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? null : palette.onAccent),
          backgroundBuilder: (context, states, child) => states.contains(WidgetState.disabled)
              ? child ?? const SizedBox.shrink()
              : DecoratedBox(decoration: BoxDecoration(gradient: OxygenChrome.actionSheen(palette, brightness)), child: child),
        );
      }
      // Preserve the existing Aero definition unchanged.
      return base.copyWith(foregroundBuilder: (context, states, child) => states.contains(WidgetState.disabled)
          ? child ?? const SizedBox.shrink()
          : DecoratedBox(decoration: BoxDecoration(gradient: AeroChrome.actionSheen(palette, brightness)), child: child));
    }
    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: palettes.dark.amber,
        brightness: brightness,
      ).copyWith(primary: palette.amber, onPrimary: palette.onAccent, surface: palette.surface),
      scaffoldBackgroundColor: palette.background,
      cardColor: palette.card,
      inputDecorationTheme: (palettes.chrome == AppChrome.aqua || palettes.chrome == AppChrome.oxygen) ? InputDecorationThemeData(
        filled: true,
        fillColor: palette.card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular((palettes.chrome == AppChrome.oxygen ? 7 : 20) * corners.scale), borderSide: BorderSide(color: palette.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular((palettes.chrome == AppChrome.oxygen ? 7 : 20) * corners.scale), borderSide: BorderSide(color: palette.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular((palettes.chrome == AppChrome.oxygen ? 7 : 20) * corners.scale), borderSide: BorderSide(color: palette.amber, width: 1.5)),
      ) : null,
      textTheme: _baseTextTheme.apply(fontFamily: font.fontFamily, bodyColor: palette.textPrimary, displayColor: palette.textPrimary),
      cardTheme: shapes?.card,
      dialogTheme: shapes?.dialog,
      chipTheme: shapes?.chip,
      popupMenuTheme: shapes?.menu,
      filledButtonTheme: palettes.chrome != AppChrome.flat ? FilledButtonThemeData(style: chromeButton(shapes?.filled.style)) : shapes?.filled,
      elevatedButtonTheme: palettes.chrome != AppChrome.flat ? ElevatedButtonThemeData(style: chromeButton(shapes?.elevated.style)) : shapes?.elevated,
      outlinedButtonTheme: shapes?.outlined,
      textButtonTheme: shapes?.text,
      extensions: [palettes, AppCorners(corners)],
      useMaterial3: true,
    );
  }
}

class _CornerShapes {
  _CornerShapes(UiCorners c)
    : card = CardThemeData(shape: _rounded(12 * c.scale)),
      dialog = DialogThemeData(shape: _rounded(28 * c.scale)),
      chip = ChipThemeData(shape: _rounded(8 * c.scale)),
      menu = PopupMenuThemeData(shape: _rounded(4 * c.scale)),
      filled = FilledButtonThemeData(style: _button(c)),
      elevated = ElevatedButtonThemeData(style: _button(c)),
      outlined = OutlinedButtonThemeData(style: _button(c)),
      text = TextButtonThemeData(style: _button(c));

  static _CornerShapes? of(UiCorners c) => c == UiCorners.standard ? null : _CornerShapes(c);

  final CardThemeData card;
  final DialogThemeData dialog;
  final ChipThemeData chip;
  final PopupMenuThemeData menu;
  final FilledButtonThemeData filled;
  final ElevatedButtonThemeData elevated;
  final OutlinedButtonThemeData outlined;
  final TextButtonThemeData text;

  static RoundedRectangleBorder _rounded(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

  static ButtonStyle _button(UiCorners c) => ButtonStyle(shape: WidgetStatePropertyAll(c == UiCorners.sharp ? _rounded(4) : const StadiumBorder()));
}
