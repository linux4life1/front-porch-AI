// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// library or its chat leaves, a condition on it (as the field, or as a

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_ratchet.dart';

const _pass = 'lib/services/chat/needs_pass.dart';

List<String> _chatServiceLibrary() => ['lib/services/chat_service.dart', ...dartFiles('lib/services/chat')];

const _stateAndRewinds = <String, String>{
  _pass: 'the gate itself',
  'lib/services/chat/needs_rewinds.dart': 'rewinds (restore, refund) of a stamp a reply carries, refunds a delete',
  'lib/services/chat/doors/entry/chat_entry.dart': 'seeds the bars at open',
  'lib/services/chat/doors/entry/group_entry.dart': 'seeds the bars at open',
  'lib/services/chat/doors/cast/cast_controller.dart': 'seeds a soft member who becomes full',
  'lib/services/chat/doors/entry/group_roster.dart': 'seeds a member who joins',
  'lib/services/chat/doors/realism/needs_seeds.dart': 'seeds from a greeting',
  'lib/services/chat/doors/session/session_seed.dart': 'seeds from an import',
  'lib/services/chat/doors/session/session_scalars.dart': 'restores the bars from a session',
  'lib/services/chat/doors/session/new_chat.dart': 'saves the bars with a session',
  'lib/services/chat/doors/realism/realism_restores.dart': 'restores the bars from a message\'s snapshot on rewind',
  'lib/services/chat/doors/realism/regen_baseline.dart': 'rewinds a regen to its stamp',
  'lib/services/chat/doors/turn/turn_stops.dart': 'rewinds a delete to its stamp',
};

const _stateAndRewindFunctions = <String, (String, String)>{
  'lib/services/chat/realism_snapshot.dart': (
    'restampPostGen',
    'restamps a speaker\'s bars into the reply\'s snapshot',
  ),
};

RegExp _asCondition(String name) => RegExp(
  '(?:if|while|assert)\\s*\\([^;{\\n]*$name(?!\\w)'
  '|$name\\s*(?:&&|\\|\\||\\?)'
  '|(?:&&|\\|\\|)\\s*!?$name(?!\\w)',
);

final _storedSwitchAsCondition = _asCondition(r'(?:(?<![.\w])_?needsSimEnabled|[\w.]*\.needsSimEnabled\(\))');
final _publicSwitchAsCondition = _asCondition(r'\.needsSimEnabled');
final _gateDefinition = RegExp(r'bool get _needsActive\b');

void main() {
  test('the Needs gate is defined once, in the Needs pass', () {
    final where = <String>[];
    for (final path in dartFiles('lib')) {
      if (DartSource.read(path).hits(_gateDefinition).isNotEmpty) {
        where.add(path);
      }
    }
    expect(where, [_pass]);
  });

  test('a condition on the stored Needs switch outside the state and rewind '
      'files is a Needs pass that bypassed the gate', () {
    final problems = <String>[];
    for (final path in _chatServiceLibrary()) {
      if (_stateAndRewinds.containsKey(path)) continue;
      final source = DartSource.read(path);
      final allowedIn = _stateAndRewindFunctions[path]?.$1;
      for (final hit in source.hits(_storedSwitchAsCondition)) {
        if (source.enclosingFunctions(hit.offset).any((f) => f.name == allowedIn)) {
          continue;
        }
        problems.add('$path:${hit.line}: ${hit.text.trim()}');
      }
    }
    expect(
      problems,
      isEmpty,
      reason:
          'Needs run behind _needsActive ($_pass). A pass that reads '
          '_needsSimEnabled runs with the Realism engine off and with the '
          'global Needs switch off. Use _needsActive, or, if the line '
          'seeds or rewinds Needs state rather than running Needs, add the '
          'file to _stateAndRewinds with its reason.\n${problems.join('\n')}',
    );
  });

  test('a leaf service does not run Needs, and the UI does not show the '
      'bars, from the public switch', () {
    const seeds = <String, String>{};
    final problems = <String>[];
    for (final path in [...dartFiles('lib/services'), ...dartFiles('lib/ui')]) {
      if (path.startsWith('lib/services/chat/') || seeds.containsKey(path)) {
        continue;
      }
      for (final hit in DartSource.read(path).hits(_publicSwitchAsCondition)) {
        problems.add('$path:${hit.line}: ${hit.text.trim()}');
      }
    }
    expect(
      problems,
      isEmpty,
      reason:
          'needsSimEnabled is the chat\'s switch, for its toggle. Needs run '
          'behind _needsActive in $_pass; give a leaf a callback from '
          'there, and show the bars from needsActive. If the line reads a '
          'card\'s seed, add the file to seeds with its reason.'
          '\n${problems.join('\n')}',
    );
  });

  test('every file allowed to read the stored switch still does', () {
    final unused = <String>[];
    for (final path in _stateAndRewinds.keys) {
      if (DartSource.read(path).hits(_storedSwitchAsCondition).isEmpty) {
        unused.add(path);
      }
    }
    for (final MapEntry(key: path, value: (name, _)) in _stateAndRewindFunctions.entries) {
      final source = DartSource.read(path);
      final used = source
          .hits(_storedSwitchAsCondition)
          .any((hit) => source.enclosingFunctions(hit.offset).any((f) => f.name == name));
      if (!used) unused.add('$path $name');
    }
    expect(unused, isEmpty, reason: 'drop these from _stateAndRewinds');
  });
}
