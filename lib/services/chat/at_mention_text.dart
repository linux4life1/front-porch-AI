// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The user's line as the transcript shows it once an `@Name` has done its
// routing job. The mention is an instruction to the app, not something said
// in the scene, so it never reaches the bubble or the prompt. Routing still
// reads the line as typed (see [kAtMentionRawTextMeta]).

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/scene_guest_director.dart';

const kAtMentionRawTextMeta = 'at_mention_raw_text';

class AtMentionText {
  const AtMentionText._();

  static const _gap = '￿';

  static String clean(String text, {required List<CharacterCard> roster}) {
    if (!text.contains('@') || text.contains(_gap)) return text;
    var out = text;
    for (final card in roster) {
      out = out.replaceAll(_mention(card.name), _gap);
    }
    if (out == text) return text;
    final run = RegExp('$_gap[ \\t]*,?[ \\t]*(?:(?:and|or|&)[ \\t]+)?$_gap', caseSensitive: false);
    while (run.hasMatch(out)) {
      out = out.replaceAll(run, _gap);
    }
    const sep = r'[,;:\-–—]';
    final rules = <(RegExp, String Function(Match))>[
      (RegExp('(^|\\n)[ \\t]*$_gap[ \\t]*$sep*[ \\t]*'), (m) => m.group(1)!),
      (RegExp('[ \\t]*$sep*[ \\t]*$_gap[ \\t]*(?=[.!?…]*[ \\t]*(\\n|\$))'), (_) => ''),
      (RegExp('[ \\t]*(?:$sep[ \\t]*)?$_gap[ \\t]*(?=[,.!?;:…])'), (_) => ''),
    ];
    while (out.contains(_gap)) {
      final before = out;
      for (final (re, to) in rules) {
        out = out.replaceAllMapped(re, to);
      }
      if (out == before) {
        out = out.replaceFirst(RegExp('[ \\t]*$_gap[ \\t]*'), ' ');
      }
    }
    if (RegExp(r'^[\s.,!?;:…\-–—]*$').hasMatch(out)) return '';
    return out.trim();
  }

  static CharacterCard? bareAddress(String text, {required List<CharacterCard> roster}) {
    if (clean(text, roster: roster).isNotEmpty) return null;
    return SceneGuestDirector.atMentionedCard(roster, text);
  }

  static String routingText(ChatMessage m) {
    final raw = (m.activeMetadata ?? m.metadata)?[kAtMentionRawTextMeta];
    final prompt = m.promptText;
    if (raw is! String) return prompt;
    final visible = m.displayText.trim();
    if (prompt == m.displayText) return raw;
    return visible.isEmpty ? '${raw.trim()} $prompt' : prompt.replaceFirst(visible, raw.trim());
  }

  static RegExp _mention(String name) {
    final variants = SceneGuestDirector.nameVariantsOf(name)..sort((a, b) => b.length.compareTo(a.length));
    if (variants.isEmpty) return RegExp(r'(?!)');
    final alt = variants.map(RegExp.escape).join('|');
    return RegExp('(?<![\\w.\\-+])@(?:$alt)(?![\\w\\-])', caseSensitive: false);
  }
}
