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

import 'package:flutter/material.dart' show Brightness, Color;

import 'package:front_porch_ai/services/storage/storage.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

Map<String, Object> webThemeWire(AppearanceSettings appearance) => WebThemeTokens.wire(appearance.resolvedPalettes(), isDark: appearance.isDark);

const List<String> kWebThemePreviewTokens = ['bg', 'surface', 'card', 'border', 'text', 'muted', 'user-bubble', 'ai-bubble', 'porch-amber'];

Map<String, Object?> appearanceWire(AppearanceSettings appearance, UiSettings ui) {
  final defaults = appearance.chatDefaults;
  String hex(Color c) => accentHex(c);
  return {
    'themeId': appearance.theme.key,
    'accent': switch (appearance.accentOverride) {
      final pick? => hex(pick),
      null => null,
    },
    'accentAdjusted': appearance.accentAdjusted,
    'accentSwatches': [for (final c in kAccentSwatches) hex(c)],
    'uiFont': appearance.font.key,
    'uiFontFamily': appearance.font.fontFamily,
    'corners': appearance.corners.key,
    'cornerScale': appearance.corners.scale,
    'chatFont': ui.globalChatFontFamily,
    'chatFontChoices': [
      for (final (label, family) in kChatFontChoices) {'label': label, 'family': family},
    ],
    'chatColors': {
      'userBubble': hex(ui.globalUserBubbleColor),
      'userText': hex(ui.globalUserTextColor),
      'aiBubble': hex(ui.globalAiBubbleColor),
      'aiText': hex(ui.globalAiTextColor),
      'dialogue': hex(ui.globalDialogueColor),
      'action': hex(ui.globalActionColor),
    },
    'chatColorDefaults': {
      'userBubble': hex(defaults.userBubble),
      'userText': hex(defaults.userText),
      'aiBubble': hex(defaults.aiBubble),
      'aiText': hex(defaults.aiText),
      'dialogue': hex(defaults.dialogue),
      'action': hex(defaults.action),
    },
    'gallery': themeGalleryWire(appearance),
  };
}

List<Map<String, Object>> themeGalleryWire(AppearanceSettings appearance) => [
  for (final theme in AppThemeId.values)
    {
      'key': theme.key,
      'label': theme.label,
      'tag': theme.tag,
      'blurb': theme.blurb,
      'dark': _previewTokens(appearance.palettesFor(theme).dark, Brightness.dark, aero: theme == AppThemeId.aero, aqua: theme == AppThemeId.aqua, oxygen: theme == AppThemeId.oxygen),
      'light': _previewTokens(appearance.palettesFor(theme).light, Brightness.light, aero: theme == AppThemeId.aero, aqua: theme == AppThemeId.aqua, oxygen: theme == AppThemeId.oxygen),
    },
];

Map<String, String> _previewTokens(AppPalette palette, Brightness brightness, {bool aero = false, bool aqua = false, bool oxygen = false}) {
  final all = WebThemeTokens.resolve(palette, brightness);
  return {for (final key in kWebThemePreviewTokens) key: all[key]!, if (aero) ...WebThemeTokens.aero(palette, brightness), if (aqua) ...WebThemeTokens.aqua(palette, brightness), if (oxygen) ...WebThemeTokens.oxygen(palette, brightness)};
}
