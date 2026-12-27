// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:collection';

import 'speech_literals.dart';

/// Extract visible Markdown labels before interpreting directions or quotes.
/// Calls can split both labels and titles. A single escape-aware scan handles
/// nested brackets, so a sentence break inside a label cannot expose a title.
class SpeechLinks {
  SpeechLinks(this._isDoubleCue);
  final bool Function(String) _isDoubleCue;
  final _literals = SpeechLiterals();
  bool _startsLine = true;
  final _pendingCode = StringBuffer();

  // A double-bracket direction can touch a parenthetical. Preserve
  // its words but continue to hide actual paths and URLs.
  static final _parenthetical = RegExp(r"^\([\p{L}\p{M}\p{N}\p{Pd}\p{Pi}\p{Pf}\s',!…，、。！？；：،؟؛।]+[.?!,:;]*\)$", unicode: true);
  static const _lookahead = 8192;
  // Keep opening brackets in separate pieces until their destination
  // closes. An invalid inner link must not consume the outer label.
  // Absolute positions let us drain old sentences without renumbering
  // the openers or rescanning the remaining text on every call.
  final _pieces = ListQueue<String>();
  final _brackets = ListQueue<({int piece, int position, int sentence})>();
  final _hidden = <int>{};
  int _first = 0;
  int _drained = 0;
  int _targetSentence = 0;
  int _position = 0;
  int get _end => _first + _pieces.length;
  int _older = 0;
  int _link = -1;
  _Target? _target;
  final _literal = StringBuffer();

  void _write(String s) {
    if (s.isEmpty) return;
    _position += s.length;
    _pieces.add(s);
  }

  bool get _cue {
    // The double-bracket grammar accepts at most 64 characters.
    if (_link < 0 || _end - _link > 67) return false;
    final label = StringBuffer();
    for (var i = _link; i < _end; i++) {
      if (_hidden.contains(i)) continue;
      final piece = _pieces.elementAt(i - _first);
      if (label.length + piece.length > 67) return false;
      label.write(piece);
    }
    return _isDoubleCue('$label]');
  }

  void _finishTarget() {
    if (_target!.dialogue) {
      _write('] ');
      _write(_literal.toString().substring(1));
    } else if (!_target!.closed) {
      _write(_literal.toString());
    } else if (_cue) {
      _write(']');
      final argument = _literal.toString().substring(1);
      if (_parenthetical.hasMatch(argument)) _write(argument);
    } else if (_link >= 0) {
      _hidden.add(_link);
    }
    _target = null;
    _literal.clear();
    _link = -1;
  }

  String push(String text, {bool last = false}) {
    final startsLine = _startsLine && _pendingCode.isEmpty;
    if (_pendingCode.isNotEmpty) {
      // Resume at the inline opener, never as a new fenced block.
      _pendingCode.write(text);
      if (!last && _pendingCode.length < _lookahead && !text.contains('`')) return '';
      text = _pendingCode.toString();
      _pendingCode.clear();
    }
    // The stream adds a space after each sentence, including newlines.
    if (text.isNotEmpty) _startsLine = text.endsWith('\n') || text.endsWith('\n ');
    var sentence = _end;
    var continuing = _target != null;
    var at = 0;
    while (at < text.length) {
      if (_target == null) {
        var from = at;
        while (at < text.length) {
          final literal = _literals.read(text, at, startsLine: startsLine, canWait: !last && text.length - at < _lookahead);
          if (literal != null) {
            _write(text.substring(from, at));
            final value = literal.value;
            if (value == null) {
              _pendingCode.write(text.substring(at));
              return '';
            }
            _write(value);
            from = at = literal.end;
            continue;
          }
          final c = text[at++];
          if (c == '\\' && at < text.length) {
            at++;
          } else if (c == '[' || (c == '!' && text.startsWith('[](', at))) {
            _write(text.substring(from, at - 1));
            _brackets.add((piece: _end, position: _position, sentence: sentence));
            // Hide the empty image's ! with its opener only if the target closes.
            if (c == '!') at++;
            _write(c == '!' ? '![' : '[');
            from = at;
          } else if (c == ']' && (_brackets.isNotEmpty || _older > 0)) {
            final open = _brackets.isEmpty ? null : _brackets.removeLast();
            if (open == null) _older--;
            if (at == text.length || text[at] != '(') continue;
            _write(text.substring(from, at - 1));
            _link = open?.piece ?? -1;
            _targetSentence = open?.sentence ?? sentence;
            _literal.write('](');
            at++;
            _target = _Target();
            break;
          }
        }
        if (_target == null) {
          _write(text.substring(from));
          break;
        }
      }
      final start = at;
      final target = _target!;
      while (at < text.length && !target.closed && !target.prose) {
        target.take(text[at]);
        if (!target.prose) at++;
      }
      _literal.write(text.substring(start, at));
      if (!last && !target.closed && !target.prose && _literal.length <= 2 * _lookahead) break;
      _finishTarget();
      if (continuing) {
        // Finishing a cue can append its last bracket. Keep it with its
        // opener even if another link starts in this same input chunk.
        sentence = _end;
        continuing = false;
      }
    }
    if (last && _target != null) _finishTarget();
    // A pending destination is bounded independently above. Keep its
    // label until we know whether to hide the '[' or finish a cue.
    if (!last && (_target != null || _brackets.isNotEmpty) && _position - _drained < _lookahead) return '';
    while (_brackets.isNotEmpty && _position - _brackets.first.position >= _lookahead) {
      _older++;
      _brackets.removeFirst();
    }
    // Split only between sentences. A newer label, its context and any
    // still-open outer label must remain together until the next call.
    var stop = _end;
    if (_target != null) stop = _targetSentence;
    if (!last && _brackets.isNotEmpty) stop = _brackets.first.sentence;
    final result = StringBuffer();
    while (_first < stop) {
      final piece = _pieces.removeFirst();
      _drained += piece.length;
      if (!_hidden.remove(_first)) result.write(piece);
      _first++;
    }
    return result.toString();
  }
}

/// A target has one destination and at most one title. As soon as a
/// sentence cannot be part of either, return it to ordinary speech.
class _Target {
  bool closed = false, prose = false, dialogue = false;
  bool _escaped = false, _gap = false, _started = false, _afterTitle = false;
  String _delimiter = '';
  int _depth = 0;
  static const _quote = {'"', '“', "'", '‘'};

  void take(String c) {
    if (_escaped) {
      _escaped = false;
    } else if (c == '\\') {
      _escaped = true;
    } else if (_delimiter.isNotEmpty) {
      if (c == _delimiter) {
        _afterTitle = _delimiter != '>';
        _gap = true;
        _delimiter = '';
      }
    } else if (c == ')' && _depth == 0) {
      closed = true;
    } else if (c.trim().isEmpty) {
      _gap = _started;
    } else if (!_started && _quote.contains(c)) {
      // Treat a quotation before any destination as dialogue, including
      // when a line break separated it from the opening parenthesis.
      dialogue = prose = true;
    } else if (_afterTitle) {
      prose = true;
    } else if (_gap) {
      if (c == '"' || c == "'" || c == '(') {
        _delimiter = c == '(' ? ')' : c;
      } else {
        prose = true;
      }
    } else {
      if (!_started && c == '<') _delimiter = '>';
      if (c == '(') _depth++;
      if (c == ')') _depth--;
      _started = true;
    }
  }
}
