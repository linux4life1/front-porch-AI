// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Context Budget session column helpers (schema v44).

part of 'database.dart';

Future<void> migrateSessionsContextBudgetV44(AppDatabase db) async {
  try {
    await db.customStatement('ALTER TABLE sessions ADD COLUMN context_budget_json TEXT');
    debugPrint('[DB] v44: added sessions.context_budget_json');
  } catch (_) { /* no-op */ }
}

extension AppDatabaseContextBudget on AppDatabase {
  Future<void> setContextBudgetJson(String sessionId, String? contextBudgetJson) async {
    Future<void> write() => customUpdate(
      'UPDATE sessions SET context_budget_json = ? WHERE id = ?',
      variables: [Variable(contextBudgetJson), Variable(sessionId)],
      updates: {sessions},
    );
    try {
      await write();
    } catch (e) {
      await migrateSessionsContextBudgetV44(this);
      try {
        await write();
      } catch (e2) {
        debugPrint('[DB] setContextBudgetJson skipped: $e2');
        return;
      }
    }
    await bumpSyncVersion();
  }

  Future<String?> getContextBudgetJson(String sessionId) async {
    try {
      final rows = await customSelect(
        'SELECT context_budget_json FROM sessions WHERE id = ?',
        variables: [Variable(sessionId)],
      ).get();
      return rows.isNotEmpty ? rows.first.read<String?>('context_budget_json') : null;
    } catch (_) {
      return null;
    }
  }
}
