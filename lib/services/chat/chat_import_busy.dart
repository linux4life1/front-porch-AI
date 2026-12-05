// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

class ChatImportBusy implements Exception {
  @override
  String toString() => 'Wait until the current reply finishes, then import.';
}
