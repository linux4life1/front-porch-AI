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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/session_state.dart';

import 'transfer_host.dart';

Future<void> backfillRagAfterImport(ChatSessionState session, TransferHost host) async {
  final sid = session.currentSessionId;
  final mem = host.memory();
  if (sid == null || mem == null) return;
  if (!mem.isOperational) return;
  final charId = host.ragCharacterId();
  if (charId.isEmpty) return;

  await host.sessions().window.awaitHistoryHydrated();
  if (session.currentSessionId != sid) return;
  var stallStreak = 0;
  const maxStall = 40;
  for (var i = 0; i < 50000; i++) {
    if (session.currentSessionId != sid) {
      debugPrint('[fpchat] RAG backfill stopped — session changed away from $sid');
      return;
    }
    if (host.turn().progress.isGenerating) {
      stallStreak++;
      if (stallStreak > maxStall) {
        debugPrint(
          '[fpchat] RAG backfill paused for generation too long — '
          'leaving remaining windows for live catch-up',
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      continue;
    }
    try {
      final pass = await host.turn().side.embedWindows(
        sessionId: sid,
        maxWindows: 1,
        shouldContinue: () => !host.turn().progress.isGenerating && session.currentSessionId == sid,
      );
      if (pass.aborted) {
        stallStreak++;
        if (stallStreak > maxStall) return;
        await Future<void>.delayed(const Duration(milliseconds: 400));
        continue;
      }
      if (!pass.hasMore) return;
      if (pass.stored == 0) {
        stallStreak++;
        if (stallStreak > maxStall) {
          debugPrint('[fpchat] RAG backfill giving up after repeated empty passes');
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
        continue;
      }
      stallStreak = 0;
    } catch (e) {
      debugPrint('[fpchat] RAG backfill after import failed: $e');
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }
}
