// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';

Future<void> disposeChatThenCloseDb(ChatService? chat, AppDatabase? db, {int rounds = 5}) async {
  chat?.dispose();
  if (db == null) return;
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
    try {
      await db.customSelect('SELECT 1').get();
    } catch (_) {
      break;
    }
  }
  await db.close();
}
