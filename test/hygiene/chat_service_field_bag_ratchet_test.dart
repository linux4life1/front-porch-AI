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
import 'chat_service_api_manifest_test.dart'
    show DartDeclaration, MemberKind, chatServiceClass, chatServiceLibrary, kChatServiceShell;

const _baselinePath = 'test/baselines/chat_service_fields.json';

Map<String, List<RatchetHit>> _fields() {
  final shell = chatServiceLibrary();
  final cls = chatServiceClass(shell);
  List<RatchetHit> instanceFields(DartDeclaration d) => [
    for (final m in d.members)
      if (m.kind == MemberKind.field && !m.isStatic) RatchetHit(d.source.path, m.line, m.line, 0, m.name, m.name),
  ];
  return {
    for (final name in cls.mixins)
      '$name (mixin)': instanceFields(
        shell.find('mixin', name) ??
            (throw StateError(
              'mixin $name (ChatService `with` clause) is not declared in the '
              '$kChatServiceShell library, so its fields cannot be counted. '
              'State does not go in a mixin: put it in the door that owns it.',
            )),
      ),
    'ChatService class body ($kChatServiceShell)': instanceFields(cls),
  };
}

void main() {
  test('ChatService fields only ever shrink', () {
    final baseline = readBaseline(_baselinePath);
    expect(baseline.keys, [kChatServiceShell], reason: '$_baselinePath holds one count, keyed by the shell library');
    final byDeclaration = _fields();
    final fields = [for (final hits in byDeclaration.values) ...hits];
    tightenBaselineIfAsked(_baselinePath, baseline, {kChatServiceShell: fields});
    final allowed = readBaseline(_baselinePath)[kChatServiceShell] ?? 0;
    final now = fields.length;
    final breakdown = [
      for (final MapEntry(:key, :value) in byDeclaration.entries) '  $key: ${value.length}',
    ].join('\n');
    if (now > allowed) {
      fail(
        'ChatService has $now instance fields; $_baselinePath allows '
        '$allowed.\n$breakdown\n'
        'New state does not go in a mixin or the shell: put it in the '
        'door that owns its domain, or a leaf class under lib/services/chat/ '
        'with explicit inputs (docs/design/chat-service-decomposition.md).',
      );
    }
    if (now < allowed) {
      fail(
        'ChatService shrank: $allowed -> $now instance fields. Good. Now '
        'lower $_baselinePath to $now in this same change (or run with '
        'FPAI_TIGHTEN_BASELINES=1), so the freed slot cannot be refilled.\n'
        '$breakdown',
      );
    }
  });
}
