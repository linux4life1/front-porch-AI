// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure helpers for Living Worlds Phase 0: resolve legacy name-based world
// refs to UUIDs, and pick a free name on import collision.

List<String> resolveWorldRefsToIds({
  required List<String> refs,
  required Map<String, String> nameToId,
  required Set<String> validIds,
  List<String>? unresolved,
}) {
  final out = <String>[];
  final seen = <String>{};
  for (final raw in refs) {
    final ref = raw.trim();
    if (ref.isEmpty) continue;
    String? id;
    if (validIds.contains(ref)) {
      id = ref;
    } else {
      id = nameToId[ref];
    }
    if (id == null) {
      unresolved?.add(ref);
      continue;
    }
    if (seen.add(id)) out.add(id);
  }
  return out;
}

String uniqueWorldName(String desired, bool Function(String name) isTaken) {
  final base = desired.trim().isEmpty ? 'Imported World' : desired.trim();
  if (!isTaken(base)) return base;
  for (var n = 2; n < 10000; n++) {
    final candidate = '$base ($n)';
    if (!isTaken(candidate)) return candidate;
  }
  return '$base (${DateTime.now().millisecondsSinceEpoch})';
}
