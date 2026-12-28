// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import '../app_colors.dart';
import '../app_palette.dart';
import '../chat_default_colors.dart';

/// Waifu Coder's moonlight/frost roles adapted to the whole app, without rain.
const aeroTheme = AppThemePalettes(
  chrome: AppChrome.aero,
  dark: AppPalette(
    background: Color(0xFF09182D), surface: Color(0xFF142C46), card: Color(0xFF1A3654), surfaceContainer: Color(0xFF203E5B),
    sunken: Color(0xFF0C2034), deepWell: Color(0xFF081629), insetPanel: Color(0xFF102740), border: Color(0xFF50799C), navigationSelection: Color(0xFF28516C),
    textPrimary: Color(0xFFF2F8FF), textSecondary: Color(0xFFC0D6EB), textTertiary: Color(0xFF9BB7D0),
    ink: Color(0xFFF2F8FF), muted: Color(0xFFBDD3E8), faint: Color(0xFF9BB7D0),
    amber: Color(0xFF8BE1FF), honey: Color(0xFFB4DBFF), terracotta: Color(0xFFF1B09D), sage: Color(0xFF8FE1D2),
    formAccent: Color(0xFF8BE1FF), onAccent: Color(0xFF082338),
    studioCard: Color(0xFF1A3654), studioRaise: Color(0xFF203E5B), studioLineStrong: Color(0xFF688FB5), studioProse: Color(0xFFF2F8FF),
    studioNarration: Color(0xFFBED4E8), studioAmberInk: Color(0xFF082338), studioTeal: Color(0xFF74E0D4), studioBad: Color(0xFFFF9D9D),
    chat: ChatDefaultColors(userBubble: Color(0xFF225A84), userText: Color(0xFFF5FBFF), aiBubble: Color(0xFF203E5B), aiText: Color(0xFFF2F8FF), dialogue: Color(0xFFFDE5AA), action: Color(0xFF9EDFFF)),
  ),
  light: AppPalette(
    background: Color(0xFFF0F7FE), surface: Color(0xFFE3EFF9), card: Color(0xFFF4FAFF), surfaceContainer: Color(0xFFDFEDF9),
    sunken: Color(0xFFD7E8F5), deepWell: Color(0xFFDAEAF8), insetPanel: Color(0xFFEBF4FC), border: Color(0xFF94B3CB), navigationSelection: Color(0xFFD3E7FB),
    textPrimary: Color(0xFF102C47), textSecondary: Color(0xFF385670), textTertiary: Color(0xFF536D84),
    ink: Color(0xFF102C47), muted: Color(0xFF385670), faint: Color(0xFF536D84),
    amber: AppColors.frostAccentLight, honey: Color(0xFF27558B), terracotta: Color(0xFF963C29), sage: Color(0xFF14675E),
    formAccent: AppColors.frostAccentLight, onAccent: Color(0xFFFFFFFF),
    studioCard: Color(0xFFF4FAFF), studioRaise: Color(0xFFDFEDF9), studioLineStrong: Color(0xFF7297B7), studioProse: Color(0xFF102C47),
    studioNarration: Color(0xFF385670), studioAmberInk: Color(0xFFFFFFFF), studioTeal: Color(0xFF14675E), studioBad: Color(0xFFA82B2B),
    chat: ChatDefaultColors(userBubble: Color(0xFFD1E9FC), userText: Color(0xFF102C47), aiBubble: Color(0xFFF4FAFF), aiText: Color(0xFF102C47), dialogue: Color(0xFF71430C), action: Color(0xFF184F9E)),
  ),
);
