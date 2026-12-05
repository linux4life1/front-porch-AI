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
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/user_bubble_dialogue.dart';
import 'package:front_porch_ai/ui/chat_components/chat_find_controller.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'external_image_widget.dart';

TextStyle _applyGoogleFont(String? fontFamily, TextStyle baseStyle) {
  if (fontFamily == null || fontFamily.isEmpty) return baseStyle;

  switch (fontFamily) {
    case 'Roboto':
      return GoogleFonts.roboto(textStyle: baseStyle);
    case 'Open Sans':
      return GoogleFonts.openSans(textStyle: baseStyle);
    case 'Lato':
      return GoogleFonts.lato(textStyle: baseStyle);
    case 'Source Sans 3':
      return GoogleFonts.sourceSans3(textStyle: baseStyle);
    case 'Nunito':
      return GoogleFonts.nunito(textStyle: baseStyle);
    case 'Poppins':
      return GoogleFonts.poppins(textStyle: baseStyle);
    case 'Montserrat':
      return GoogleFonts.montserrat(textStyle: baseStyle);
    case 'Raleway':
      return GoogleFonts.raleway(textStyle: baseStyle);
    case 'Work Sans':
      return GoogleFonts.workSans(textStyle: baseStyle);
    case 'DM Sans':
      return GoogleFonts.dmSans(textStyle: baseStyle);
    case 'Quicksand':
      return GoogleFonts.quicksand(textStyle: baseStyle);
    case 'Rubik':
      return GoogleFonts.rubik(textStyle: baseStyle);
    case 'Karla':
      return GoogleFonts.karla(textStyle: baseStyle);
    case 'Merriweather':
      return GoogleFonts.merriweather(textStyle: baseStyle);
    case 'Playfair Display':
      return GoogleFonts.playfairDisplay(textStyle: baseStyle);
    case 'Roboto Mono':
      return GoogleFonts.robotoMono(textStyle: baseStyle);
    case 'Fira Code':
      return GoogleFonts.firaCode(textStyle: baseStyle);
    case 'Source Code Pro':
      return GoogleFonts.sourceCodePro(textStyle: baseStyle);
    case 'serif':
      return baseStyle.copyWith(fontFamily: 'Times New Roman');
    case 'sans-serif':
      return baseStyle.copyWith(fontFamily: 'Arial');
    case 'monospace':
      return baseStyle.copyWith(fontFamily: 'Courier New');
    default:
      return baseStyle.copyWith(fontFamily: fontFamily);
  }
}

final _markdownImageRegex = RegExp(r'!\[([^\]]*)\]\((https?://[^)]+)\)');

class StyledChatMessage extends StatefulWidget {
  final String text;
  final bool isUser;
  final bool plainProse;
  final bool? externalImagesAllowed;
  final Future<bool> Function()? onRequestImagePermission;
  final CharacterCard? character;
  final ChatThemePreset? themePreset;
  final ChatThemeOverrides? themeOverrides;

  final FindLeafState? find;

  final bool onPage;

  const StyledChatMessage({
    super.key, required this.text, required this.isUser, this.plainProse = false, this.externalImagesAllowed, this.onRequestImagePermission, this.character, this.themePreset, this.themeOverrides,
    this.find, this.onPage = false,
  });

  @override
  State<StyledChatMessage> createState() => _StyledChatMessageState();
}

class _StyledChatMessageState extends State<StyledChatMessage> {
  String? _parseSource;
  List<RegExpMatch>? _imageMatches;
  final Map<
    String, List<({int start, int end, String matchText, StyledTokenType type})>
  > _tokenCache = {};

  (String?, Color, Color, Color)? _styleKey;
  TextStyle? _plainStyle;
  TextStyle? _dialogueStyle;
  TextStyle? _actionStyle;
  TextStyle? _rootStyle;

  List<({int start, int end, String matchText, StyledTokenType type})> _tokensFor(String segment) =>
      _tokenCache.putIfAbsent(segment, () => tokenizeChat(segment).toList());

  void _refreshStyles(StorageService storageService) {
    final character = widget.character;
    final fontFamily = storageService.uiSettings.getChatFontFamily(
      character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
    );
    final textColor = widget.isUser
        ? storageService.uiSettings.getUserTextColor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          )
        : storageService.uiSettings.getAiTextColor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          );
    final dialogueColor = widget.isUser
        ? storageService.uiSettings.userBubbleDialogueColorFor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          )
        : storageService.uiSettings.getDialogueColor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          );
    final actionColor = widget.isUser
        ? storageService.uiSettings.userBubbleActionColorFor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          )
        : storageService.uiSettings.getActionColor(
            character, themePreset: widget.themePreset, themeOverrides: widget.themeOverrides,
          );
    final pageInk = widget.onPage && AppColors.isLight(context);
    final key = (
      fontFamily, pageInk ? AppColors.textPrimary(context) : textColor, pageInk ? ChatColors.quoteInkOf(context) : dialogueColor, pageInk ? ChatColors.narrationInkOf(context) : actionColor,
    );
    if (key == _styleKey) return;
    _styleKey = key;
    final (_, ink, quote, narration) = key;
    _plainStyle = _applyGoogleFont(fontFamily, readingSurfaceStyle(color: ink));
    _dialogueStyle = _applyGoogleFont(
      fontFamily, readingSurfaceStyle(color: quote, fontWeight: FontWeight.w500),
    );
    _actionStyle = _applyGoogleFont(
      fontFamily, readingSurfaceStyle(color: narration),
    );
    _rootStyle = _applyGoogleFont(
      fontFamily, readingSurfaceStyle(color: ink, height: 1.4),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storageService = Provider.of<StorageService>(context);
    final text = widget.text;
    _refreshStyles(storageService);
    final readingScaler = readingTextScaler(
      storageService.uiSettings.textScale,
    );
    final findSplit = FindLeafSplit(
      widget.find, AppColors.porchHoneyOf(context),
    );

    if (!identical(text, _parseSource)) {
      _parseSource = text;
      _tokenCache.clear();
      _imageMatches = _markdownImageRegex.allMatches(text).toList();
    }
    final imageMatches = _imageMatches!;
    if (widget.plainProse || imageMatches.isEmpty) {
      return _buildStyledText(text, 0, readingScaler, findSplit);
    }

    final widgets = <Widget>[];
    int lastEnd = 0;

    for (final match in imageMatches) {
      if (match.start > lastEnd) {
        final (textBefore, at) = _trimmed(text, lastEnd, match.start);
        if (textBefore.isNotEmpty) {
          widgets.add(
            _buildStyledText(textBefore, at, readingScaler, findSplit),
          );
        }
      }

      final altText = match.group(1) ?? '';
      final imageUrl = match.group(2)!;

      widgets.add(
        ExternalImageWidget(
          url: imageUrl, altText: altText, allowed: widget.externalImagesAllowed, onRequestPermission: widget.onRequestImagePermission,
        ),
      );

      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      final (textAfter, at) = _trimmed(text, lastEnd, text.length);
      if (textAfter.isNotEmpty) {
        widgets.add(_buildStyledText(textAfter, at, readingScaler, findSplit));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: widgets,
    );
  }

  (String, int) _trimmed(String text, int start, int end) {
    final raw = text.substring(start, end);
    final lead = raw.length - raw.trimLeft().length;
    return (raw.trim(), start + lead);
  }

  Widget _buildStyledText(
    String segment, int segmentOffset, TextScaler readingScaler, FindLeafSplit findSplit,
  ) {
    final tokens = widget.plainProse
        ? const <
            ({int start, int end, String matchText, StyledTokenType type})
          >[]
        : _tokensFor(segment);

    final spans = <TextSpan>[];
    int lastEnd = 0;
    for (final t in tokens) {
      if (t.start > lastEnd) {
        spans.addAll(
          findSplit.expand(
            segment.substring(lastEnd, t.start), _plainStyle, offset: segmentOffset + lastEnd,
          ),
        );
      }
      spans.addAll(
        findSplit.expand(
          t.matchText, t.type == StyledTokenType.dialogue ? _dialogueStyle : _actionStyle, offset: segmentOffset + t.start,
        ),
      );
      lastEnd = t.end;
    }
    if (lastEnd < segment.length) {
      spans.addAll(
        findSplit.expand(
          segment.substring(lastEnd), _plainStyle, offset: segmentOffset + lastEnd,
        ),
      );
    }

    if (spans.isEmpty) {
      return Text(segment, style: _rootStyle, textScaler: readingScaler);
    }

    return Text.rich(
      TextSpan(style: _rootStyle, children: spans), textScaler: readingScaler,
    );
  }
}
