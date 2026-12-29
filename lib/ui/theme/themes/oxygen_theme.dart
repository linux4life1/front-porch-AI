// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import '../app_palette.dart';
import '../chat_default_colors.dart';

/// KDE 4-era satin silver / slate graphite with restrained blue focus.
const oxygenTheme = AppThemePalettes(
  chrome: AppChrome.oxygen,
  dark: AppPalette(
    background: Color(0xFF101923), surface: Color(0xFF303941), card: Color(0xFF374149), surfaceContainer: Color(0xFF424D56),
    sunken: Color(0xFF202932), deepWell: Color(0xFF101720), insetPanel: Color(0xFF28333B), border: Color(0xFF82919D), navigationSelection: Color(0xFF2C526B),
    textPrimary: Color(0xFFFFFFFF), textSecondary: Color(0xFFDBE4EA), textTertiary: Color(0xFFC4D2DC),
    ink: Color(0xFFFFFFFF), muted: Color(0xFFDBE4EA), faint: Color(0xFFC4D2DC),
    amber: Color(0xFF92D9FF), honey: Color(0xFFAADFF8), terracotta: Color(0xFFFFB6AF), sage: Color(0xFF99DEB3),
    formAccent: Color(0xFF92D9FF), onAccent: Color(0xFF132D40),
    studioCard: Color(0xFF374149), studioRaise: Color(0xFF424D56), studioLineStrong: Color(0xFF82919D), studioProse: Color(0xFFFFFFFF),
    studioNarration: Color(0xFFDBE4EA), studioAmberInk: Color(0xFF132D40), studioTeal: Color(0xFF99DEB3), studioBad: Color(0xFFFFA6A0),
    chat: ChatDefaultColors(userBubble: Color(0xFF285574), userText: Color(0xFFF9FCFF), aiBubble: Color(0xFF374149), aiText: Color(0xFFFFFFFF), dialogue: Color(0xFFFFE5AA), action: Color(0xFFADE3FF)),
  ),
  light: AppPalette(
    background: Color(0xFFE6E8EA), surface: Color(0xFFDCE0E3), card: Color(0xFFF4F5F6), surfaceContainer: Color(0xFFD6DCE1),
    sunken: Color(0xFFD1D7DB), deepWell: Color(0xFFC5CDD3), insetPanel: Color(0xFFE9EDF0), border: Color(0xFF83939E), navigationSelection: Color(0xFFD0E5F5),
    textPrimary: Color(0xFF152334), textSecondary: Color(0xFF304453), textTertiary: Color(0xFF405565),
    ink: Color(0xFF152334), muted: Color(0xFF304453), faint: Color(0xFF405565),
    amber: Color(0xFF145A91), honey: Color(0xFF235B87), terracotta: Color(0xFF973D32), sage: Color(0xFF21674A),
    formAccent: Color(0xFF145A91), onAccent: Color(0xFFFFFFFF),
    studioCard: Color(0xFFF4F5F6), studioRaise: Color(0xFFD6DCE1), studioLineStrong: Color(0xFF83939E), studioProse: Color(0xFF152334),
    studioNarration: Color(0xFF304453), studioAmberInk: Color(0xFFFFFFFF), studioTeal: Color(0xFF21674A), studioBad: Color(0xFFAA3030),
    chat: ChatDefaultColors(userBubble: Color(0xFFD2E5F5), userText: Color(0xFF152334), aiBubble: Color(0xFFF4F5F6), aiText: Color(0xFF152334), dialogue: Color(0xFF78450D), action: Color(0xFF145A91)),
  ),
);
