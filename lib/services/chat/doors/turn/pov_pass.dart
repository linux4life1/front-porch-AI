// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'speaker_history.dart';

/// Evidence is captured before dispatch, never reconstructed from model text.
class PovPass {
  PovPass(this.view, this.lane, this.start, this.end, this.currentView)
    : digest = view.prefix(end),
      proof = view.sources(view.delivered(start, end - start));

  final SpeakerHistory view;
  final String lane;
  final int start;
  final int end;
  final SpeakerHistory? Function() currentView;
  final String digest;
  final Map<String, String> proof;
  String? recap;

  bool get valid {
    final current = currentView();
    return current != null &&
        identical(current.member, view.member) &&
        current.messages.length >= end &&
        digest == current.prefix(end);
  }

  void finish() {
    final member = view.member;
    if (member == null || !valid) return;
    final state = member.povMemory;
    // A rejected or omitted proposal leaves the last approved recap intact.
    final previous = lane == 'journal' ? view.recap : '';
    final summary = recap ?? previous;
    state[lane] = {
      'end': end,
      'digest': digest,
      if (summary.isNotEmpty) 'recap': summary.split(RegExp(r'\s+')).take(180).join(' '),
    };
    member.povMemory = state;
  }

  // A revision can depend on any delivered row. Existing revision tools
  // provide a handle only, so retain the complete visible delta.
  List<int> revisionPositions(String? previous) {
    final old = previous == null || previous.isEmpty ? [] : jsonDecode(previous);
    return <int>{...old.cast<int>(), ...proof.keys.map(int.parse)}.toList()..sort();
  }

  Map<String, dynamic> evidence(List<int> positions) => {
    'povSources': {for (final p in positions) '$p': proof['$p']!},
  };

  String metadata(String? original, List<int> positions) {
    final root = original == null || original.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(original) as Map<String, dynamic>;
    final old = root['povSources'];
    root['povSources'] = {if (old is Map) ...old, ...view.sources(positions)};
    return jsonEncode(root);
  }
}
