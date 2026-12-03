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

import 'package:flutter/material.dart' show Color;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

Future<void> applyAppearanceWrite(StorageService storage, Map<String, dynamic> body) async {
  final appearance = storage.appearance;

  final themeId = body['themeId'];
  if (themeId is String && AppThemeId.values.any((t) => t.key == themeId)) {
    await appearance.setTheme(AppThemeId.fromKey(themeId));
  }

  final accent = body['accent'];
  if (accent is String) {
    if (accent.isEmpty) {
      await appearance.setAccentOverride(null);
    } else {
      final pick = parseAccentHex(accent);
      if (pick != null) await appearance.setAccentOverride(pick);
    }
  }

  final font = body['uiFont'];
  if (font is String && UiFont.values.any((f) => f.key == font)) {
    await appearance.setFont(UiFont.fromKey(font));
  }

  final corners = body['corners'];
  if (corners is String && UiCorners.values.any((c) => c.key == corners)) {
    await appearance.setCorners(UiCorners.fromKey(corners));
  }

  if (body['resetAppearance'] == true) {
    await appearance.resetCustomisations();
  }

  final ui = storage.uiSettings;
  final chatFont = body['chatFont'];
  if (chatFont is String && isChatFontFamily(chatFont)) {
    await ui.setGlobalChatFontFamily(chatFont);
  }

  final colors = body['chatColors'];
  if (colors is Map) {
    final setters = <String, Future<void> Function(Color)>{
      'userBubble': ui.setGlobalUserBubbleColor,
      'userText': ui.setGlobalUserTextColor,
      'aiBubble': ui.setGlobalAiBubbleColor,
      'aiText': ui.setGlobalAiTextColor,
      'dialogue': ui.setGlobalDialogueColor,
      'action': ui.setGlobalActionColor,
    };
    for (final MapEntry(key: key, value: set) in setters.entries) {
      final color = parseAccentHex(colors[key]?.toString());
      if (color != null) await set(color);
    }
  }

  if (body['resetChatColors'] == true) await ui.resetChatColors();
}
