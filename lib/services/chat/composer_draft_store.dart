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

import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';

String composerDraftOwnerForCharacter(String stableGroupId) => 'composer_draft.$stableGroupId';

String composerDraftOwnerForGroup(String groupId) => 'composer_draft.group_$groupId';

class ComposerDraftStore {
  ComposerDraftStore(this._db);

  final AppDatabase _db;

  Future<void> saveDraft({
    required String? sessionId,
    required String ownerKey,
    required bool fresh,
    required String text,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (text.isEmpty) {
      if (sessionId != null) {
        await _db.setComposerDraft(sessionId, null);
      }
      await prefs.remove(ownerKey);
      return;
    }
    if (!fresh && sessionId != null && await _db.sessionExists(sessionId)) {
      await _db.setComposerDraft(sessionId, text);
    } else {
      await prefs.setString(ownerKey, text);
    }
  }

  Future<String> loadDraft({required String? sessionId, required String ownerKey, required bool fresh}) async {
    if (!fresh && sessionId != null && await _db.sessionExists(sessionId)) {
      return await _db.getComposerDraft(sessionId) ?? '';
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(ownerKey) ?? '';
  }
}
