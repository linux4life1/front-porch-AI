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

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

typedef HomeLibraryActivity = ({Map<String, DateTime> lastActivity, Map<String, int> messageCounts});

Future<HomeLibraryActivity> loadHomeLibraryActivity(AppDatabase db, CharacterRepository charRepo) async {
  final msgCounts = await db.getMessageCountsPerCharacter();
  final lastActivity = await db.getLastActivityPerCharacter();

  final newMsgCount = <String, int>{};
  final newCache = <String, DateTime>{};

  for (final card in charRepo.characters) {
    final stableId = card.stableGroupId;
    if (card.dbId != null) {
      final dbKey = card.dbId!; // matches what is stored in sessions for 1:1
      if (msgCounts.containsKey(dbKey)) {
        newMsgCount[stableId] = msgCounts[dbKey]!;
      }
      if (lastActivity.containsKey(dbKey)) {
        newCache[stableId] = lastActivity[dbKey]!;
      }
    }
  }
  return (lastActivity: newCache, messageCounts: newMsgCount);
}

File resolveHomeCardImage(BuildContext context, CharacterCard c) {
  final repo = Provider.of<CharacterRepository>(context, listen: false);
  final cover = repo.coverImageFileFor(c);
  if (cover != null) return cover;
  final storage = Provider.of<StorageService>(context, listen: false);
  return storage.resolveCharacterImage(c.imagePath ?? '');
}
