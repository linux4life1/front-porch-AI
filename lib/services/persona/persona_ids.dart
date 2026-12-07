// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

int _lastPersonaId = 0;

String newPersonaId() {
  final now = DateTime.now().millisecondsSinceEpoch;
  _lastPersonaId = now > _lastPersonaId ? now : _lastPersonaId + 1;
  return '$_lastPersonaId';
}

void notePersonaIds(Iterable<String> ids) {
  for (final id in ids) {
    final value = int.tryParse(id);
    if (value != null && value > _lastPersonaId) _lastPersonaId = value;
  }
}
