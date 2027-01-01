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

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'book_page_colors.dart';
import 'chat_default_colors.dart';
import 'studio_colors.dart';

const Color _porchAmberReadable = Color(0xFFA84B06);

@immutable
class AppPalette {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.surfaceContainer,
    required this.sunken,
    required this.deepWell,
    required this.insetPanel,
    required this.border,
    required this.navigationSelection,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.amber,
    required this.honey,
    required this.terracotta,
    required this.sage,
    required this.formAccent,
    required this.onAccent,
    required this.studioCard,
    required this.studioRaise,
    required this.studioLineStrong,
    required this.studioProse,
    required this.studioNarration,
    required this.studioAmberInk,
    required this.studioTeal,
    required this.studioBad,
    this.chat = ChatDefaultColors.porchDark,
    this.page = BookPageColors.cream,
  });

  final Color background;

  final Color surface;

  final Color card;

  final Color surfaceContainer;

  final Color sunken;

  final Color deepWell;

  final Color insetPanel;

  final Color border;

  final Color navigationSelection;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  final Color ink;
  final Color muted;
  final Color faint;

  final Color amber;
  final Color honey;
  final Color terracotta;
  final Color sage;

  final Color formAccent;

  final Color onAccent;

  final Color studioCard;
  final Color studioRaise;
  final Color studioLineStrong;
  final Color studioProse;
  final Color studioNarration;
  final Color studioAmberInk;
  final Color studioTeal;
  final Color studioBad;

  final ChatDefaultColors chat;

  final BookPageColors page;

  static const AppPalette porchDark = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    card: AppColors.card,
    surfaceContainer: AppColors.surfaceContainer,
    sunken: AppColors.sunkenSurface,
    deepWell: AppColors.deepWell,
    insetPanel: AppColors.insetPanel,
    border: StudioColors.line,
    navigationSelection: Color.from(alpha: 0.08, red: 1, green: 1, blue: 1),
    textPrimary: Colors.white,
    textSecondary: Colors.white70,
    textTertiary: Colors.white38,
    ink: AppColors.slateInk,
    muted: AppColors.slateMuted,
    faint: AppColors.slateFaint,
    amber: AppColors.porchAmber,
    honey: AppColors.porchHoney,
    terracotta: AppColors.porchTerracotta,
    sage: AppColors.journalAccent,
    formAccent: AppColors.formMasterAccent,
    onAccent: AppColors.onChaosAccent,
    studioCard: StudioColors.card,
    studioRaise: StudioColors.raise,
    studioLineStrong: StudioColors.lineStrong,
    studioProse: StudioColors.prose,
    studioNarration: StudioColors.narration,
    studioAmberInk: StudioColors.amberInk,
    studioTeal: StudioColors.teal,
    studioBad: StudioColors.bad,
    chat: ChatDefaultColors.porchDark,
  );

  static const AppPalette porchLight = AppPalette(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    card: AppColors.lightCard,
    surfaceContainer: AppColors.surfaceContainerLight,
    sunken: AppColors.sunkenSurfaceLight,
    deepWell: AppColors.deepWellLight,
    insetPanel: AppColors.insetPanelLight,
    border: AppColors.lightBorder,
    navigationSelection: Color(0xFFF3E0C4),
    textPrimary: Colors.black87,
    textSecondary: Colors.black54,
    textTertiary: Colors.black45,
    ink: AppColors.slateInkLight,
    muted: AppColors.slateMutedLight,
    faint: AppColors.slateFaintLight,
    amber: _porchAmberReadable,
    honey: AppColors.porchHoneyLight,
    terracotta: AppColors.porchTerracottaLight,
    sage: AppColors.journalAccentLight,
    formAccent: _porchAmberReadable,
    onAccent: Colors.white,
    studioCard: StudioColors.cardLight,
    studioRaise: StudioColors.raiseLight,
    studioLineStrong: StudioColors.lineStrongLight,
    studioProse: StudioColors.proseLight,
    studioNarration: StudioColors.mutedLight,
    studioAmberInk: StudioColors.amberInkLight,
    studioTeal: StudioColors.tealLight,
    studioBad: StudioColors.badLight,
    chat: ChatDefaultColors.porchLight,
  );

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    final pair = theme.extension<AppThemePalettes>() ?? AppThemePalettes.porch;
    return theme.brightness == Brightness.light ? pair.light : pair.dark;
  }

  static AppPalette lerp(AppPalette a, AppPalette b, double t) {
    Color c(Color Function(AppPalette p) role) => Color.lerp(role(a), role(b), t)!;
    return AppPalette(
      background: c((p) => p.background),
      surface: c((p) => p.surface),
      card: c((p) => p.card),
      surfaceContainer: c((p) => p.surfaceContainer),
      sunken: c((p) => p.sunken),
      deepWell: c((p) => p.deepWell),
      insetPanel: c((p) => p.insetPanel),
      border: c((p) => p.border),
      navigationSelection: c((p) => p.navigationSelection),
      textPrimary: c((p) => p.textPrimary),
      textSecondary: c((p) => p.textSecondary),
      textTertiary: c((p) => p.textTertiary),
      ink: c((p) => p.ink),
      muted: c((p) => p.muted),
      faint: c((p) => p.faint),
      amber: c((p) => p.amber),
      honey: c((p) => p.honey),
      terracotta: c((p) => p.terracotta),
      sage: c((p) => p.sage),
      formAccent: c((p) => p.formAccent),
      onAccent: c((p) => p.onAccent),
      studioCard: c((p) => p.studioCard),
      studioRaise: c((p) => p.studioRaise),
      studioLineStrong: c((p) => p.studioLineStrong),
      studioProse: c((p) => p.studioProse),
      studioNarration: c((p) => p.studioNarration),
      studioAmberInk: c((p) => p.studioAmberInk),
      studioTeal: c((p) => p.studioTeal),
      studioBad: c((p) => p.studioBad),
      chat: ChatDefaultColors.lerp(a.chat, b.chat, t),
      page: BookPageColors.lerp(a.page, b.page, t),
    );
  }

  List<Object> get _roles => [
    background,
    surface,
    card,
    surfaceContainer,
    sunken,
    deepWell,
    insetPanel,
    border,
    navigationSelection,
    textPrimary,
    textSecondary,
    textTertiary,
    ink,
    muted,
    faint,
    amber,
    honey,
    terracotta,
    sage,
    formAccent,
    onAccent,
    studioCard,
    studioRaise,
    studioLineStrong,
    studioProse,
    studioNarration,
    studioAmberInk,
    studioTeal,
    studioBad,
    chat,
    page,
  ];

  @override
  bool operator ==(Object other) => other is AppPalette && listEquals(_roles, other._roles);

  @override
  int get hashCode => Object.hashAll(_roles);
}

enum AppChrome { flat, aero, aqua, oxygen }

@immutable
class AppThemePalettes extends ThemeExtension<AppThemePalettes> {
  const AppThemePalettes({required this.dark, required this.light, this.chrome = AppChrome.flat});

  final AppChrome chrome;

  final AppPalette dark;
  final AppPalette light;

  static const AppThemePalettes porch = AppThemePalettes(dark: AppPalette.porchDark, light: AppPalette.porchLight);

  @override
  AppThemePalettes copyWith({AppPalette? dark, AppPalette? light, AppChrome? chrome}) => AppThemePalettes(dark: dark ?? this.dark, light: light ?? this.light, chrome: chrome ?? this.chrome);

  @override
  AppThemePalettes lerp(AppThemePalettes? other, double t) {
    if (other == null) return this;
    return AppThemePalettes(dark: AppPalette.lerp(dark, other.dark, t), light: AppPalette.lerp(light, other.light, t), chrome: t < .5 ? chrome : other.chrome);
  }

  @override
  bool operator ==(Object other) => other is AppThemePalettes && other.dark == dark && other.light == light && other.chrome == chrome;

  @override
  int get hashCode => Object.hash(dark, light, chrome);
}
