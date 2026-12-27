// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Protect literal Markdown during the link scan. Destinations and titles
/// are consumed by SpeechLinks and cannot change the surrounding code state.
class SpeechLiterals {
  String? _fence;
  static final _delimiter = RegExp(r'`+|~{3,}');
  static final _ticks = RegExp(r'`+');
  static final _lineEnd = RegExp(r'[ \t]*(?:\r?\n|$)');
  static final _infoTicks = RegExp(r'[^\n`]*`');
  static final _escape = RegExp(r'\\(\[\[[^\[\]\\\n]{1,64}\]\]|[\\`\[\]<>^*])');

  // Escape the prefix itself, so user input cannot forge a marker.
  static const _symbols = '[]<>^*\\_`\uE000';
  static final _symbol = RegExp(r'[\[\]<>^*\\_`\uE000]');
  static final _protected = RegExp(r'\uE000([0-9])');

  static String _protect(String text) => text.replaceAllMapped(_symbol, (m) => '\uE000${_symbols.indexOf(m[0]!)}');
  static String restore(String text) => text.replaceAllMapped(_protected, (m) => _symbols[int.parse(m[1]!)]);

  // A call can split one line into multiple sentences. Only a true line
  // boundary (with up to three leading spaces) can open or close a fence.
  static bool _atMargin(String text, int at, bool startsLine) {
    for (var spaces = 0; spaces <= 3; spaces++, at--) {
      if (at == 0) return startsLine;
      if (text[at - 1] != ' ') return text[at - 1] == '\n';
    }
    return false;
  }

  /// A null value within a match means an inline span needs more input.
  ({int end, String? value})? read(String text, int at, {required bool startsLine, required bool canWait}) {
    final c = text[at];
    final fence = _fence;
    if (c == '`' || c == '~') {
      final run = _delimiter.matchAsPrefix(text, at);
      if (run != null) {
        final marker = run[0]!;
        final margin = marker.length >= 3 && _atMargin(text, at, startsLine);
        if (fence != null) {
          if (margin && marker.startsWith(fence) && _lineEnd.matchAsPrefix(text, run.end) != null) _fence = null;
        } else if (margin && (c == '~' || _infoTicks.matchAsPrefix(text, run.end) == null)) {
          _fence = marker;
        } else if (c == '`') {
          // Unlike a fence, an unmatched inline delimiter is plain text.
          // Never let it expose the destination of a later Markdown link.
          for (final close in _ticks.allMatches(text, run.end)) {
            if (close[0] == marker) return (end: close.end, value: _protect(text.substring(run.end, close.start)));
          }
          if (canWait) return (end: run.end, value: null);
        }
        return (end: run.end, value: marker);
      }
    }
    if (fence != null) {
      final next = text.indexOf(_delimiter, at + 1);
      final stop = next < 0 ? text.length : next;
      return (end: stop, value: _protect(text.substring(at, stop)));
    }
    if (c == '\\') {
      final escape = _escape.matchAsPrefix(text, at);
      if (escape != null) return (end: escape.end, value: _protect(escape[1]!));
    }
    if (c == '\uE000') return (end: at + 1, value: _protect(c));
    return null;
  }
}
