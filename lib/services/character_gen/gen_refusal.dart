// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

bool isBackendRefusal(Object error) {
  final text = error.toString();
  if (_statusRefusal.hasMatch(text)) return true;
  if (!text.contains('API error')) return false;
  return _refusalWords.hasMatch(text);
}

String refusalMessage(Object error) =>
    error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').replaceFirst(RegExp(r'^API error:\s*'), '').trim();

final _statusRefusal = RegExp(r'\b(HTTP|status|code)\s*:?\s*40[123]\b', caseSensitive: false);

final _refusalWords = RegExp(
  r'api[ _-]?key|unauthori[sz]ed|forbidden|billing|balance|subscription|'
  r'quota|insufficient (credits?|funds)|payment required|permission|'
  r'not allowed to use',
  caseSensitive: false,
);
