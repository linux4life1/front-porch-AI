// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_ratchet.dart';

const _gateFile = 'lib/services/chat_service.dart';

List<String> _chatServiceLibrary() => ['lib/services/chat_service.dart', ...dartFiles('lib/services/chat')];

const _ownSwitch = <String, (int, String)>{
  'lib/services/chat/doors/controls/controls_door.dart': (
    6,
    'declares it; the public switch, for test doubles; hands the session '
        'store the chat\'s own switch, to read and write; the gate; the '
        'switch\'s setter',
  ),
  'lib/services/chat/doors/session/session_scalars.dart': (2, 'restores it from the session row'),
  'lib/services/chat/doors/session/session_saver.dart': (2, 'saves it, never the gate'),
  'lib/services/chat/doors/entry/chat_entry.dart': (
    6,
    'resets it; seeds a new 1:1 chat from the card, then ORs the default',
  ),
  'lib/services/chat/doors/session/new_chat.dart': (2, 'seeds a new chat from the card'),
  'lib/services/chat/doors/session/session_seed.dart': (5, 'seeds an import; exports and imports it in a chat package'),
  'lib/services/chat/doors/session/walk_back.dart': (4, 'keeps it across a fork walk-back'),
  'lib/services/chat/doors/entry/group_entry.dart': (3, 'resets it; seeds a group chat from its group'),
  'lib/services/chat/doors/entry/group_fork.dart': (
    3,
    'carries a 1:1 chat\'s choice, and its state, into the group it becomes',
  ),
  'lib/services/chat/doors/realism/scalar_carries.dart': (
    3,
    'carries the choice into a cast change (the survivor\'s own switch is '
        'read from its member entry now, so this file only writes the '
        'chat\'s)',
  ),
  'lib/services/chat/doors/realism/core_wiring.dart': (2, 'a silent card seeds Needs from the chat\'s own choice'),
};

const _ownSwitchShown = <String, String>{
  'lib/services/chat/existing_chats_offer.dart': 'counts the open chat when its own switch is off',
  'lib/services/web/facade/chat_realism_read.dart': 'the insight panel says a change waits for the reply',
};

final _rawSwitch = RegExp(r'(?<![\w.])_realismChatSwitch\b');
final _publicSwitch = RegExp(r'\.realismChatSwitch\b');
final _gateDefinition = RegExp(r'bool get _realismEnabled\b');

final _gateSetter = RegExp(r'set _realismEnabled\b|_realismEnabled\s*=(?![=>])');

bool _isLibraryFile(String path, DartSource source) =>
    path == 'lib/services/chat_service.dart' || source.source.contains("part of '../chat_service.dart';");

final _rawClosure = RegExp(r'\(\)\s*=>\s*_realismChatSwitch\b');
final _argName = RegExp(r'(\w+)\s*:\s*$');

String? _argumentNameBefore(String code, int offset) {
  final from = offset < 80 ? 0 : offset - 80;
  return _argName.firstMatch(code.substring(from, offset))?[1];
}

const _rawLeafInputs = {'chatRealism'};

void main() {
  test('the Realism gate is defined once, with no setter', () {
    final where = <String>[];
    final setters = <String>[];
    for (final path in dartFiles('lib')) {
      final source = DartSource.read(path);
      if (!_isLibraryFile(path, source)) continue;
      if (source.hits(_gateDefinition).isNotEmpty) where.add(path);
      for (final hit in source.hits(_gateSetter)) {
        setters.add('$path:${hit.line}: ${hit.text.trim()}');
      }
    }
    expect(where, [_gateFile]);
    expect(
      setters,
      isEmpty,
      reason:
          'write the chat\'s own switch, _realismChatSwitch; the gate is '
          'read-only.\n${setters.join('\n')}',
    );
  });

  test("the chat's own Realism switch is named exactly where, and as often "
      'as, a chat stores, seeds or carries it', () {
    final problems = <String>[];
    for (final path in _chatServiceLibrary()) {
      final hits = DartSource.read(path).hits(_rawSwitch);
      final pinned = _ownSwitch[path]?.$1 ?? 0;
      if (hits.length == pinned) continue;
      problems.add(
        '$path: $pinned pinned, ${hits.length} found\n'
        '${hits.map((h) => '  ${h.line}: ${h.text.trim()}').join('\n')}',
      );
    }
    expect(
      problems,
      isEmpty,
      reason:
          'Realism runs behind _realismEnabled ($_gateFile): Porch Life '
          'allows it AND the chat\'s switch. A pass reading '
          '_realismChatSwitch runs with Porch Life off; a save, seed or '
          'carry reading the gate overwrites the chat\'s choice. Fix the '
          'line, or, if it really stores, seeds or carries the chat\'s '
          'choice, change its count in _ownSwitch with the reason.'
          '\n${problems.join('\n')}',
    );
  });

  test('every leaf is handed the gate, except its one own-choice input', () {
    final problems = <String>[];
    for (final path in _chatServiceLibrary()) {
      final source = DartSource.read(path);
      for (final m in _rawClosure.allMatches(source.code)) {
        final name = _argumentNameBefore(source.code, m.start);
        if (_rawLeafInputs.contains(name)) continue;
        problems.add('$path:${source.lineOf(m.start) + 1}: ${m[0]}');
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('the public switch is read only to show its position', () {
    final problems = <String>[];
    for (final path in [...dartFiles('lib/services'), ...dartFiles('lib/ui')]) {
      if (_ownSwitchShown.containsKey(path)) continue;
      if (path == 'lib/services/chat_service.dart' || path.startsWith('lib/services/chat/chat_service_')) {
        continue;
      }
      for (final hit in DartSource.read(path).hits(_publicSwitch)) {
        problems.add('$path:${hit.line}: ${hit.text.trim()}');
      }
    }
    expect(
      problems,
      isEmpty,
      reason:
          'realismChatSwitch is the chat\'s own choice, for its toggle. '
          'Whether Realism runs is realismEnabled. If the line shows the '
          'switch, add the file to _ownSwitchShown with its reason.'
          '\n${problems.join('\n')}',
    );
  });

  test('every file allowed to show the switch still does', () {
    final unused = [
      for (final path in _ownSwitchShown.keys)
        if (DartSource.read(path).hits(_publicSwitch).isEmpty) path,
    ];
    expect(unused, isEmpty, reason: 'drop these from _ownSwitchShown');
  });
}
