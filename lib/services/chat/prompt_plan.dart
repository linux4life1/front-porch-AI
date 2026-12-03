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

class PromptSection {
  final String id;

  final String label;

  final bool inSystem;

  final bool rendered;

  final bool counted;

  String text;

  PromptSection({
    required this.id,
    required this.text,
    this.label = '',
    this.inSystem = false,
    this.rendered = true,
    this.counted = true,
  });
}

class PromptPlan {
  final List<PromptSection> _sections = [];

  PromptSection add({
    required String id,
    required String text,
    String label = '',
    bool inSystem = false,
    bool rendered = true,
    bool counted = true,
  }) {
    if (_sections.any((s) => s.id == id)) {
      throw StateError('duplicate prompt section id: $id');
    }
    final s = PromptSection(id: id, text: text, label: label, inSystem: inSystem, rendered: rendered, counted: counted);
    _sections.add(s);
    return s;
  }

  PromptSection section(String id) => _sections.firstWhere((s) => s.id == id);

  String _join(bool Function(PromptSection) where) => _sections.where(where).map((s) => s.text).join();

  String get systemText => _join((s) => s.inSystem && s.rendered);

  String get userText => _join((s) => !s.inSystem && s.rendered);

  String get fixedCountText => _join((s) => s.counted);

  String get fullText => '$systemText\n$userText';

  Map<String, int> budgetEstimates() {
    final byLabel = <String, int>{};
    for (final s in _sections) {
      if (s.label.isEmpty || s.text.isEmpty) continue;
      byLabel[s.label] = (byLabel[s.label] ?? 0) + s.text.length;
    }
    return {
      for (final e in byLabel.entries)
        if (e.value > 0) e.key: (e.value / 4).ceil(),
    };
  }

  Map<String, String> sectionTexts() {
    final byLabel = <String, String>{};
    for (final s in _sections) {
      if (s.label.isEmpty || s.text.isEmpty) continue;
      byLabel[s.label] = '${byLabel[s.label] ?? ''}${s.text}';
    }
    return byLabel;
  }
}

List<String> openOwnLines(List<String> blocks) {
  var lineOpen = true;
  final out = <String>[];
  for (final b in blocks) {
    if (b.isEmpty) {
      out.add(b);
      continue;
    }
    out.add(lineOpen && !b.startsWith('\n') ? '\n$b' : b);
    lineOpen = !b.endsWith('\n');
  }
  return out;
}
