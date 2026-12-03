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

import 'package:front_porch_ai/utils/utils.dart';

final _htmlCommentRe = RegExp(r'<!--.*?-->', dotAll: true);

String variantDisplayText(String text) {
  final noThink = stripThinkTags(text);
  final noComments = noThink.replaceAll(_htmlCommentRe, '\n');
  final cleaned = noComments
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r' *\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (cleaned.isEmpty) {
    return noThink.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
  return cleaned;
}

String variantSnippet(String text, {int maxWords = 15}) {
  final cleaned = variantDisplayText(text).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned.isEmpty) return '';
  final words = cleaned.split(' ');
  if (words.length <= maxWords) return cleaned;
  return '${words.take(maxWords).join(' ')}…';
}

int variantApproxTokens(int charCount) => charCount <= 0 ? 0 : (charCount / 4).ceil();

enum VariantKind { greet, regen }

String variantKindLabel(VariantKind kind) => switch (kind) {
  VariantKind.greet => 'Greet',
  VariantKind.regen => 'Regen',
};

String variantRowLabel(VariantKind kind, int index) =>
    kind == VariantKind.regen && index == 0 ? 'Original' : variantKindLabel(kind);

class VariantOption {
  final int index;
  final String snippet;
  final String text;
  final int charCount;
  final int tokenCount;
  final bool isCurrent;
  final VariantKind kind;

  const VariantOption({
    required this.index,
    required this.snippet,
    required this.charCount,
    required this.isCurrent,
    this.text = '',
    this.tokenCount = 0,
    this.kind = VariantKind.regen,
  });

  String get label => variantRowLabel(kind, index);

  Map<String, dynamic> toJson() => {
    'index': index,
    'snippet': snippet,
    'text': text,
    'charCount': charCount,
    'tokenCount': tokenCount,
    'current': isCurrent,
    'kind': kind.name,
    'label': label,
  };
}

List<VariantOption> buildVariantOptions(List<String> texts, int currentIndex, {VariantKind kind = VariantKind.regen}) {
  if (texts.isEmpty) return const [];
  final current = currentIndex.clamp(0, texts.length - 1);
  return [for (var i = 0; i < texts.length; i++) _option(texts[i], i, isCurrent: i == current, kind: kind)];
}

VariantOption _option(String raw, int index, {required bool isCurrent, required VariantKind kind}) {
  final shown = variantDisplayText(raw);
  return VariantOption(
    index: index,
    snippet: variantSnippet(raw),
    text: shown,
    charCount: shown.length,
    tokenCount: variantApproxTokens(shown.length),
    isCurrent: isCurrent,
    kind: kind,
  );
}

bool shouldReadRoomForGreeting(int index, {bool hasAuthoredSeed = false, bool firstMesEmpty = false}) =>
    (index > 0 || firstMesEmpty) && !hasAuthoredSeed;

bool usesGreetingPicker({
  required int messageIndex,
  required bool isUser,
  required int greetCount,
  required int swipeCount,
  bool userHasReplied = false,
}) {
  if (userHasReplied) return false;
  if (messageIndex != 0 || isUser) return false;
  if (swipeCount > 1) return false;
  return greetCount > 1;
}
