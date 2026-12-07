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

import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/services/chargen/chargen.dart';

class InterviewRow {
  InterviewRow(this.id, this.q, this.c);

  final int id;
  InterviewQuestion q;
  final TextEditingController c;
}

class CreatorInterview {
  CreatorInterview() {
    _rows.addAll(_rowsFor(standardInterviewQuestions()));
  }

  final List<InterviewRow> _rows = [];
  int _nextId = 0;
  NarrativeVoice _voice = NarrativeVoice.defaults;
  NarrativePronouns _pronouns = NarrativePronouns.they;
  String _voiceKey = '';

  bool skipped = false;

  List<InterviewRow> get rows => List.unmodifiable(_rows);

  bool get isStandard {
    if (_rows.length != kStandardInterviewKeys.length) return false;
    for (var i = 0; i < _rows.length; i++) {
      final q = _rows[i].q;
      if (q.key != kStandardInterviewKeys[i] || q.text != null) return false;
    }
    return true;
  }

  bool get atCap => _rows.length >= kInterviewQuestionCap;

  List<InterviewQuestion>? get forRun => skipped ? const [] : forTemplate;

  List<InterviewQuestion>? get forTemplate => isStandard ? null : [for (final r in _rows) r.q];

  void applyVoice(NarrativeVoice voice, NarrativePronouns pronouns) {
    _voice = voice;
    _pronouns = pronouns;
    final key = '${voice.perspective.name}/${voice.tense.name}/${pronouns.subject}';
    if (key == _voiceKey) return;
    _voiceKey = key;
    for (final r in _rows) {
      if (r.q.isStandard && !r.q.isEdited) r.c.text = _textOf(r.q);
    }
  }

  void edit(int i, String text) {
    skipped = false;
    final r = _rows[i];
    r.q = r.q.withText(text);
    if (r.c.text != text) r.c.text = text;
  }

  bool remove(int i) {
    if (_rows[i].q.isConditional) return false;
    _disposeAfterFrame([_rows.removeAt(i).c]);
    return true;
  }

  bool add() {
    if (atCap) return false;
    skipped = false;
    _rows.add(_row(const InterviewQuestion(text: '')));
    return true;
  }

  void move(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    _rows.insert(newIndex, _rows.removeAt(oldIndex));
  }

  void reset() {
    skipped = false;
    _replace(standardInterviewQuestions());
  }

  String toPrefs() => isStandard ? '' : jsonEncode(InterviewQuestion.listToJson([for (final r in _rows) r.q]));

  void restoreList(List<InterviewQuestion>? qs) => qs == null ? reset() : _replace(qs);

  void restore(String raw) {
    if (raw.trim().isEmpty) {
      reset();
      return;
    }
    try {
      final list = InterviewQuestion.listFromJson(jsonDecode(raw));
      if (list == null) throw const FormatException('not a list');
      _replace(list);
    } catch (e) {
      debugPrint(
        'CharacterCreator: saved interview questions unreadable, using the '
        'standard set: $e',
      );
      reset();
    }
  }

  void dispose() {
    for (final r in _rows) {
      r.c.dispose();
    }
    _rows.clear();
  }

  String _textOf(InterviewQuestion q) => interviewQuestionText(q, voice: _voice, pronouns: _pronouns);

  InterviewRow _row(InterviewQuestion q) => InterviewRow(_nextId++, q, TextEditingController(text: _textOf(q)));

  List<InterviewRow> _rowsFor(List<InterviewQuestion> qs) => [for (final q in qs) _row(q)];

  void _replace(List<InterviewQuestion> qs) {
    final old = [for (final r in _rows) r.c];
    _rows
      ..clear()
      ..addAll(_rowsFor(qs));
    _disposeAfterFrame(old);
  }

  void _disposeAfterFrame(List<TextEditingController> old) {
    if (old.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }
}
