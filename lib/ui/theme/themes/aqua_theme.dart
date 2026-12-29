// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import '../app_palette.dart';
import '../chat_default_colors.dart';

/// Pearl, brushed silver and jewel blue, with a modern graphite dark option.
/// All reading surfaces are opaque; Aqua is intentionally unlike Aero.
const aquaTheme = AppThemePalettes(
  chrome: AppChrome.aqua,
  // Reserve headroom for the optional chat weather tint and thick fog.
  dark: AppPalette(
    background: Color(0xFF121D2A), surface: Color(0xFF303C4D), card: Color(0xFF313E50), surfaceContainer: Color(0xFF38495C),
    sunken: Color(0xFF202D3C), deepWell: Color(0xFF172331), insetPanel: Color(0xFF263646), border: Color(0xFF70869C), navigationSelection: Color(0xFF365D82),
    textPrimary: Color(0xFFFFFFFF), textSecondary: Color(0xFFDAE6F2), textTertiary: Color(0xFFC9DBEB),
    ink: Color(0xFFFFFFFF), muted: Color(0xFFDAE6F2), faint: Color(0xFFC9DBEB),
    amber: Color(0xFFA4D9FF), honey: Color(0xFFBFE3FF), terracotta: Color(0xFFFFB7A9), sage: Color(0xFF9BE4C8),
    formAccent: Color(0xFFA4D9FF), onAccent: Color(0xFF142C44),
    studioCard: Color(0xFF313E50), studioRaise: Color(0xFF38495C), studioLineStrong: Color(0xFF8298B0), studioProse: Color(0xFFF6FAFF),
    studioNarration: Color(0xFFDAE6F2), studioAmberInk: Color(0xFF142C44), studioTeal: Color(0xFF9BE4C8), studioBad: Color(0xFFFFA5A4),
    chat: ChatDefaultColors(userBubble: Color(0xFF28577F), userText: Color(0xFFF5FBFF), aiBubble: Color(0xFF313E50), aiText: Color(0xFFF6FAFF), dialogue: Color(0xFFFFE6A7), action: Color(0xFFB5E3FF)),
  ),
  light: AppPalette(
    background: Color(0xFFDFE7F2), surface: Color(0xFFE4E8ED), card: Color(0xFFF9FBFD), surfaceContainer: Color(0xFFDDE3EA),
    sunken: Color(0xFFD4DFEC), deepWell: Color(0xFFD1DBE8), insetPanel: Color(0xFFEDF2F8), border: Color(0xFF8597AE), navigationSelection: Color(0xFFCBDEFA),
    textPrimary: Color(0xFF102439), textSecondary: Color(0xFF314A60), textTertiary: Color(0xFF3A526A),
    ink: Color(0xFF102439), muted: Color(0xFF314A60), faint: Color(0xFF3A526A),
    amber: Color(0xFF144C9F), honey: Color(0xFF235B99), terracotta: Color(0xFF923B2C), sage: Color(0xFF1D6B53),
    formAccent: Color(0xFF144C9F), onAccent: Color(0xFFFFFFFF),
    studioCard: Color(0xFFF9FBFD), studioRaise: Color(0xFFDDE3EA), studioLineStrong: Color(0xFF879BB4), studioProse: Color(0xFF172C42),
    studioNarration: Color(0xFF314A60), studioAmberInk: Color(0xFFFFFFFF), studioTeal: Color(0xFF1D6B53), studioBad: Color(0xFFA82929),
    chat: ChatDefaultColors(userBubble: Color(0xFFD5E9FC), userText: Color(0xFF172C42), aiBubble: Color(0xFFF9FBFD), aiText: Color(0xFF172C42), dialogue: Color(0xFF724209), action: Color(0xFF184F9E)),
  ),
);
