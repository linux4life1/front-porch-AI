// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/world_from_wiki/world_from_wiki.dart';

typedef WorldProgressLine = ({String at, String text});

class WorldProgressLog {
  WorldProgressLog({DateTime Function()? now, this.keep = 12}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  final int keep;

  DateTime? _since;
  DateTime? _stepSince;
  final List<WorldProgressLine> _lines = [];

  List<WorldProgressLine> get lines => List.unmodifiable(_lines);

  List<WorldProgressLine> get earlier =>
      _lines.length < 2 ? const [] : _lines.sublist(0, _lines.length - 1).reversed.toList();

  String get current => _lines.isEmpty ? '' : _lines.last.text;

  bool get running => _since != null;

  Duration get elapsed => _since == null ? Duration.zero : _now().difference(_since!);

  String get elapsedLabel => worldElapsedLabel(elapsed);

  Duration get onStep => _stepSince == null ? Duration.zero : _now().difference(_stepSince!);

  String get onStepLabel => worldElapsedLabel(onStep);

  void start() {
    _since = _now();
    _stepSince = null;
    _lines.clear();
  }

  void stop() => _since = null;

  void note(String text) {
    final line = text.trim();
    if (line.isEmpty || line == current) return;
    _lines.add((at: elapsedLabel, text: line));
    _stepSince = _now();
    while (_lines.length > keep) {
      _lines.removeAt(0);
    }
  }
}
