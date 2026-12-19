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
import 'dart:io';

import 'package:drift/drift.dart' as drift;

import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';

class GroupMemberExtWriter {
  GroupMemberExtWriter(this.deps);

  final ControlsDeps deps;

  Future<void> persist({String? memberId}) {
    if (deps.session.activeGroup == null) return Future<void>.value();
    final targets = [
      for (final c in deps.session.groupCharacters)
        if (memberId == null || deps.session.characterIdFor(c) == memberId) c,
    ];
    final groups = deps.graph().groups;
    final write = groups.memberExtWrites.then((_) => _writeGroupMemberExtensions(targets));
    groups.memberExtWrites = write.catchError((Object _) {});
    return write;
  }

  Future<void> _writeGroupMemberExtensions(List<CharacterCard> targets) async {
    if (deps.characters() != null) {
      final v2Service = V2CardService();
      final db = deps.db();

      for (final char in targets) {
        final ext = char.frontPorchExtensions ?? FrontPorchExtensions();
        ext.ensureStableId();
        char.frontPorchExtensions = ext;

        Future<void> savePng() async {
          final path = char.imagePath;
          if (path != null && await File(path).exists()) await v2Service.saveCardAsPng(char, path, path);
        }

        final memberId = char.dbId;
        if (memberId == null) {
          await savePng();
        } else {
          await db.transaction(() async {
            await db.checkCharacterVoiceActivation('member:$memberId', null, lockWriter: true);
            await savePng();
            await db.updateGroupMember(GroupMembersCompanion(id: drift.Value(memberId), frontPorchExtensions: drift.Value(jsonEncode(ext.toJson()))));
          });
        }
      }
    }

    await deps.saveChat();
    deps.notify();
  }
}
