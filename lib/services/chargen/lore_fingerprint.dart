// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which lorebook entries the user changed by hand. The generator stamps each
// entry it writes with a fingerprint of its text in the entry's free
// `extensions` map (which already round-trips the database and card files);
// an entry whose text no longer matches is the user's, and a rewrite keeps
// it. An entry with no stamp counts as hand-edited too: if some path drops
// the map, nothing the user wrote is lost.

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:front_porch_ai/models/models.dart';

const kLoreGeneratedKey = 'fp_generated';

String loreEntryFingerprint(LorebookEntry entry) =>
    sha1.convert(utf8.encode(jsonEncode([entry.name, entry.keys, entry.content]))).toString();

void stampLoreFingerprints(Lorebook? book) {
  if (book == null) return;
  for (final e in book.entries) {
    e.extensions = {...e.extensions, kLoreGeneratedKey: loreEntryFingerprint(e)};
  }
}

bool isHandEdited(LorebookEntry entry) => entry.extensions[kLoreGeneratedKey] != loreEntryFingerprint(entry);

Lorebook mergeRewrittenLorebook({required Lorebook current, required Lorebook generated}) {
  final kept = current.entries.where(isHandEdited).toList();
  final keptNames = {for (final e in kept) e.name.trim().toLowerCase()};
  final keptAnchor = kept.any((e) => e.constant);
  final fresh = generated.entries
      .where((e) => !keptNames.contains(e.name.trim().toLowerCase()) && !(keptAnchor && e.constant))
      .iterator;
  final out = <LorebookEntry>[];
  for (final e in current.entries) {
    if (isHandEdited(e)) {
      out.add(e);
    } else if (fresh.moveNext()) {
      out.add(fresh.current);
    }
  }
  while (fresh.moveNext()) {
    out.add(fresh.current);
  }
  return Lorebook(
    entries: out,
    scanDepth: current.scanDepth,
    tokenBudget: current.tokenBudget,
    recursiveScanning: current.recursiveScanning,
    extensions: Map<String, dynamic>.from(current.extensions),
  );
}
