// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_palette.dart';

class AppColors {
  AppColors._();

  static const Color surface = Color(0xFF1F1913);

  static const Color background = Color(0xFF1B1611);

  static const Color card = Color(0xFF251E17);

  static const Color userBubble = Color(0xFF3B82F6);

  static const Color userText = Colors.white;

  static const Color aiBubble = Color(0xFF374151);

  static const Color dialogue = Colors.amberAccent;

  static const Color action = Color(0xFF90CAF9);

  static const Color lightBackground = Color(0xFFF8F4ED);

  static const Color lightCard = Colors.white;

  static const Color lightSurface = Color(0xFFF0EBE3);

  static const Color surfaceContainer = Color(0xFF30271E);

  static const Color surfaceContainerLight = Color(0xFFEDE7DF);

  static const Color lightBorder = Color(0xFFD4CFC6);

  static Color surfaceContainerOf(BuildContext context) => AppPalette.of(context).surfaceContainer;

  static const Color userBubbleLight = Color(0xFF3B82F6);

  static const Color userTextLight = Colors.white;

  static const Color aiBubbleLight = Color(0xFFE5E7EB);

  static const Color aiTextLight = Colors.black87;

  static const Color dialogueLight = Color(0xFFB45309);

  static const Color actionLight = Color(0xFF1565C0);

  static bool isLight(BuildContext context) => Theme.of(context).brightness == Brightness.light;

  static Color textPrimary(BuildContext context) => AppPalette.of(context).textPrimary;

  static Color textSecondary(BuildContext context) => AppPalette.of(context).textSecondary;

  static Color textTertiary(BuildContext context) => AppPalette.of(context).textTertiary;

  static Color iconPrimary(BuildContext context) => AppPalette.of(context).textPrimary;

  static Color iconSecondary(BuildContext context) => AppPalette.of(context).textSecondary;

  static Color resolve(BuildContext context, Color dark, Color light) => isLight(context) ? light : dark;

  static Color backgroundOf(BuildContext context) => AppPalette.of(context).background;

  static Color cardOf(BuildContext context) => AppPalette.of(context).card;

  static Color surfaceOf(BuildContext context) => AppPalette.of(context).surface;

  static Color borderOf(BuildContext context) => AppPalette.of(context).border;

  static const Color logError = Color(0xFFFF6B6B);

  static const Color logWarn = Color(0xFFFFD93D);

  static const Color logReady = Color(0xFF69F0AE);

  static const Color logLoading = Color(0xFF93C5FD);

  static const Color logDefault = Color(0xFF86EFAC);

  static const List<Color> presetColors = [
    Color(0xFF3B82F6), // Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFEF4444), // Red
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFF14B8A6), // Teal
    Color(0xFFF97316), // Orange
    Color(0xFF6366F1), // Indigo
    Color(0xFF06B6D4), // Cyan
    Color(0xFF84CC16), // Lime
  ];

  static const Color verifiedAccent = Color(0xFF009688);
  static const Color verifiedAccentLight = Color(0xFF009688);
  static Color verifiedAccentOf(BuildContext context) => resolve(context, verifiedAccent, verifiedAccentLight);

  static const Color bondHigh = Colors.greenAccent;
  static const Color bondHighLight = Color(0xFF2E7D32);
  static Color bondHighOf(BuildContext context) => resolve(context, bondHigh, bondHighLight);

  static const Color bondMid = Colors.blueAccent;
  static const Color bondMidLight = Color(0xFF1565C0);
  static Color bondMidOf(BuildContext context) => resolve(context, bondMid, bondMidLight);

  static const Color bondLow = Colors.orangeAccent;
  static const Color bondLowLight = Color(0xFFE65100);
  static Color bondLowOf(BuildContext context) => resolve(context, bondLow, bondLowLight);

  static const Color bondNeg = Colors.redAccent;
  static const Color bondNegLight = Color(0xFFC62828);
  static Color bondNegOf(BuildContext context) => resolve(context, bondNeg, bondNegLight);

  static const Color trustHigh = Colors.tealAccent;
  static const Color trustHighLight = Color(0xFF00695C);
  static Color trustHighOf(BuildContext context) => resolve(context, trustHigh, trustHighLight);

  static const Color formMasterAccent = porchAmber;

  static Color formAccentOf(BuildContext context) => AppPalette.of(context).formAccent;

  static Color onAccentOf(BuildContext context) => AppPalette.of(context).onAccent;

  static const Color relationshipAccent = Colors.pinkAccent;
  static const Color relationshipAccentLight = Color(0xFFC2185B);
  static Color relationshipAccentOf(BuildContext context) =>
      resolve(context, relationshipAccent, relationshipAccentLight);

  static const Color emotionAccent = Colors.purpleAccent;
  static const Color emotionAccentLight = Color(0xFF7B1FA2);
  static Color emotionAccentOf(BuildContext context) => resolve(context, emotionAccent, emotionAccentLight);

  static const Color optionalAccent = Colors.tealAccent;
  static Color optionalAccentOf(BuildContext context) => resolve(context, optionalAccent, const Color(0xFF00695C));

  static const Color timeDayAccent = Colors.amberAccent;
  static const Color timeDayAccentLight = Color(0xFFB45309);
  static Color timeDayAccentOf(BuildContext context) => resolve(context, timeDayAccent, timeDayAccentLight);

  static const Color taskAccent = Colors.orangeAccent;
  static const Color taskAccentLight = Color(0xFFC2410C);
  static Color taskAccentOf(BuildContext context) => resolve(context, taskAccent, taskAccentLight);

  static const Color porchTerracotta = Color(0xFFE29578);
  static const Color porchTerracottaLight = Color(0xFF9C4B2F);
  static Color porchTerracottaOf(BuildContext context) => AppPalette.of(context).terracotta;

  static const Color porchHoney = Color(0xFFE9C46A);
  static const Color porchHoneyLight = Color(0xFF8F6400);
  static Color porchHoneyOf(BuildContext context) => AppPalette.of(context).honey;

  static const Color porchAmber = Color(0xFFF4A259);
  static const Color porchAmberLight = Color(0xFFB45309);
  static Color porchAmberOf(BuildContext context) => AppPalette.of(context).amber;

  static const Color journalAccent = Color(0xFF4DB6AC);
  static const Color journalAccentLight = Color(0xFF00796B);
  static Color journalAccentOf(BuildContext context) => AppPalette.of(context).sage;

  static const Color lustAccent = Color(0xFFFB7185);
  static const Color lustAccentLight = Color(0xFFBE123C);
  static Color lustAccentOf(BuildContext context) => resolve(context, lustAccent, lustAccentLight);

  static const Color lustDeep = Color(0xFFF43F5E);
  static const Color lustDeepLight = Color(0xFF9F1239);
  static Color lustDeepOf(BuildContext context) => resolve(context, lustDeep, lustDeepLight);

  static const Color frostAccent = Color(0xFF38BDF8);
  static const Color frostAccentLight = Color(0xFF1D4ED8);
  static Color frostAccentOf(BuildContext context) => resolve(context, frostAccent, frostAccentLight);

  static const Color chaosAccent = Color(0xFFFFD166);
  static const Color chaosAccentLight = Color(0xFF9A6B15);
  static Color chaosAccentOf(BuildContext context) => resolve(context, chaosAccent, chaosAccentLight);

  static const Color chaosAccentDim = Color(0xFFFFC233);
  static const Color chaosAccentDimLight = Color(0xFFB8860B);
  static Color chaosAccentDimOf(BuildContext context) => resolve(context, chaosAccentDim, chaosAccentDimLight);

  static const Color onChaosAccent = Color(0xFF1A1200);

  static Color inkOn(Color fill) =>
      ThemeData.estimateBrightnessForColor(fill) == Brightness.light ? onChaosAccent : Colors.white;

  static const Color chaosCalm = Color(0xFF2EC4B6);
  static const Color chaosCalmLight = Color(0xFF0F766E);
  static Color chaosCalmOf(BuildContext context) => resolve(context, chaosCalm, chaosCalmLight);
  static const Color chaosHot = Color(0xFFE63946);
  static const Color chaosHotLight = Color(0xFFB3261E);
  static Color chaosHotOf(BuildContext context) => resolve(context, chaosHot, chaosHotLight);

  static const Color trustAccent = Color(0xFFFFB300);
  static const Color trustAccentLight = Color(0xFFB45309);
  static Color trustAccentOf(BuildContext context) => resolve(context, trustAccent, trustAccentLight);

  static const Color negativeAccent = Color(0xFFEF5350);
  static const Color negativeAccentLight = Color(0xFFD32F2F);
  static Color negativeAccentOf(BuildContext context) => resolve(context, negativeAccent, negativeAccentLight);

  static const Color fixationAccent = Color(0xFFE040FB);
  static const Color fixationAccentLight = Color(0xFF7B1FA2);
  static Color fixationAccentOf(BuildContext context) => resolve(context, fixationAccent, fixationAccentLight);

  static const Color sunkenSurface = Color(0xFF14110E);
  static const Color sunkenSurfaceLight = Color(0xFFE9E2D8);
  static Color sunkenSurfaceOf(BuildContext context) => AppPalette.of(context).sunken;

  static const Color deepWell = Color(0xFF100E0B);
  static const Color deepWellLight = Color(0xFFF0EBE3);
  static Color deepWellOf(BuildContext context) => AppPalette.of(context).deepWell;

  static const Color insetPanel = Color(0xFF1A1510);
  static const Color insetPanelLight = Color(0xFFF3EEE6);
  static Color insetPanelOf(BuildContext context) => AppPalette.of(context).insetPanel;
  static const Color slateInk = Color(0xFFEFE6DA);
  static const Color slateInkLight = Color(0xFF2A231C);
  static Color slateInkOf(BuildContext context) => AppPalette.of(context).ink;
  static const Color slateMuted = Color(0xFFA89A89);
  static const Color slateMutedLight = Color(0xFF6E6357);
  static Color slateMutedOf(BuildContext context) => AppPalette.of(context).muted;
  static const Color slateFaint = Color(0xFF7A6E62);
  static const Color slateFaintLight = Color(0xFF9A8E82);
  static Color slateFaintOf(BuildContext context) => AppPalette.of(context).faint;

  static Color hairlineOf(BuildContext context, double alpha) =>
      resolve(context, Colors.white.withValues(alpha: alpha), Colors.black.withValues(alpha: alpha * 0.9));
  static const Color alertRed = Color(0xFFF87171);
  static const Color alertRedLight = Color(0xFFB91C1C);
  static Color alertRedOf(BuildContext context) => resolve(context, alertRed, alertRedLight);

  static const Color onPorchAmber = Color(0xFF241505);
  static const Color onJournalAccent = Color(0xFF062B27);
  static const Color loadExperts = Color(0xFFA9612B);
  static const Color onLoadExperts = Color(0xFFFFF7EE);
  static const Color loadWorking = Color(0xFF7A6E62);
  static const Color loadEngine = Color(0xFFA89A89);
  static const Color onLoadEngine = Color(0xFF1B1611);
  static const Color loadOver = Color(0xFF7F1D1D);
  static const Color loadOverStripe = Color(0xFF991B1B);
  static const Color onLoadOver = Color(0xFFFEE2E2);
  static const Color loadUnusedStripe = Color(0xFF3E3328);
  static const Color loadUnusedStripeLight = Color(0xFFD4CFC6);
  static Color loadUnusedStripeOf(BuildContext context) => resolve(context, loadUnusedStripe, loadUnusedStripeLight);

  static const Color stoopBg0 = Color(0xFF0E0C09);
  static const Color stoopBg0Light = Color(0xFFFAF5EA);

  static const Color stoopBg1 = Color(0xFF14110D);
  static const Color stoopBg1Light = Color(0xFFF3ECDC);

  static const Color stoopCard = Color(0xFF191510);
  static const Color stoopCardLight = Color(0xFFFFFDF6);

  static const Color stoopCard2 = Color(0xFF201A13);
  static const Color stoopCard2Light = Color(0xFFF6EFDF);

  static const Color stoopBorder = Color(0xFF2C251B);
  static const Color stoopBorderLight = Color(0xFFE3D9C1);
  static const Color stoopBorderHi = Color(0xFF3F3522);
  static const Color stoopBorderHiLight = Color(0xFFCFC2A2);

  static const Color stoopCream = Color(0xFFF3ECDD);
  static const Color stoopCreamLight = Color(0xFF2E2718);
  static const Color stoopCream2 = Color(0xFFCFC5B0);
  static const Color stoopCream2Light = Color(0xFF5C5340);
  static const Color stoopMute = Color(0xFF9A8F76);
  static const Color stoopMuteLight = Color(0xFF86795C);
  static const Color stoopFaint = Color(0xFF6E654F);
  static const Color stoopFaintLight = Color(0xFFA89C7F);

  static const Color stoopAmber = Color(0xFFF5A623);
  static const Color stoopAmberHi = Color(0xFFFFC44D);
  static const Color stoopAmberDeep = Color(0xFFC97F16);
  static const Color stoopAmberTextLight = Color(0xFFA9690C);

  static const Color stoopAmberInk = Color(0xFF241502);

  static const Color stoopEmber = Color(0xFFE8833A);
  static const Color stoopEmberText = Color(0xFFFFB08A);
  static const Color stoopEmberTextLight = Color(0xFFB54E10);

  static const Color stoopTeal = Color(0xFF4CB8A4);
  static const Color stoopTealText = Color(0xFF74D6C2);
  static const Color stoopTealTextLight = Color(0xFF1F7A67);

  static const Color stoopDusk = Color(0xFF5F9EC7);
  static const Color stoopDuskLight = Color(0xFF3E749B);

  static const Color stoopCheckGold = Color(0xFFE8B923);

  static const Color stoopCheckBlue = Color(0xFF1D9BF0); // theme-keep: hub verification blue

  static const Color stoopCheckSilver = Color(0xFFC0C7D1);
  static Color navigationSelectionOf(BuildContext context) => AppPalette.of(context).navigationSelection;
}
