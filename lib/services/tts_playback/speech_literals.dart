// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Keep Markdown literals out of cue recognition until text goes to speech.
/// Code delimiters can straddle sentences during live playback.
class SpeechLiterals {
  String? _code;
  static final _token = RegExp(r'\\[\\`\[<^*]|\x60+|~{3,}|[\[<^*\uE000]');
  static const _symbols = '[<^*\uE000';
  static final _protected = RegExp(r'\uE000([0-4])');

  String protect(String text) => text.replaceAllMapped(_token, (m) {
    final token = m[0]!;
    if (token.startsWith('`') || token.startsWith('~~~')) {
      if (_code == null) {
        _code = token;
      } else if (_code == token) {
        _code = null;
      }
      return token;
    }
    final escaped = token.startsWith('\\');
    if (!escaped && _code == null && token != '\uE000') return token;
    final symbol = escaped ? token[1] : token;
    final index = _symbols.indexOf(symbol);
    final literal = index < 0 ? symbol : '\uE000$index';
    return escaped && _code != null ? '\\$literal' : literal;
  });

  String restore(String text) => text.replaceAllMapped(_protected, (m) => _symbols[int.parse(m[1]!)]);
}
