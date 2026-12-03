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

import 'package:front_porch_ai/services/image/civitai_client.dart';
import 'package:front_porch_ai/services/image/civitai_credentials.dart';
import 'package:front_porch_ai/services/image/civitai_search_pages.dart';

import '../studio_civitai_key.dart';

typedef CivitaiAsked = ({String query, String base, bool adult});

class CivitaiSearchResults {
  List<CivitaiModelRow> rows = const [];

  CivitaiAsked? asked;
  String? cursor;
  bool searching = false;

  bool errorFromSearch = false;
  String _lastWords = '';
  int _seq = 0;

  int begin() => ++_seq;

  bool isCurrent(int seq) => seq == _seq;

  void drop() {
    _seq++;
    searching = false;
  }

  bool clear() {
    drop();
    rows = const [];
    cursor = null;
    asked = null;
    final fromSearch = errorFromSearch;
    errorFromSearch = false;
    return fromSearch;
  }

  bool wordsChanged(String words) {
    if (words == _lastWords) return false;
    _lastWords = words;
    return rows.isNotEmpty || cursor != null || searching || errorFromSearch;
  }
}

typedef CivitaiSearchPage = ({bool found, List<CivitaiModelRow> rows, String? cursor, String note});

Future<CivitaiSearchPage?> fetchCivitaiSearchPage({
  required CivitaiAsked asked,
  required bool lora,
  required CivitaiSearchCall get,
  required String? cursor,
  required List<CivitaiModelRow> have,
  required CivitaiKeyController keys,
  required bool Function() current,
}) async {
  final relay = CivitaiRelay(await CivitaiCredentialStore.open());
  final plan = await relay.planSearch(
    accountId: 'local',
    query: asked.query,
    adult: asked.adult,
    lora: lora,
    baseModel: asked.base,
  );
  if (!current()) return null;
  if (plan.needsCredential || plan.uri == null) {
    return (
      found: false,
      rows: const <CivitaiModelRow>[],
      cursor: null,
      note: civitaiSearchNote(kind: CivitaiHttpKind.needsCredential, hadKey: keys.saved, rows: 0),
    );
  }
  final found = await civitaiSearchPages(
    first: plan.uri!,
    headers: {if (plan.authorization != null) 'Authorization': plan.authorization!},
    includeAdult: asked.adult,
    get: get,
    cursor: cursor,
  );
  if (!current()) return null;
  final rows = cursor != null ? _withNew(have, found.rows) : found.rows;
  return (
    found: true,
    rows: rows,
    cursor: found.nextCursor,
    note: civitaiSearchNote(
      kind: found.kind,
      hadKey: keys.saved || plan.authorization != null,
      rows: found.kind == CivitaiHttpKind.ok ? rows.length : 0,
      more: !found.exhausted,
      scanned: found.scanned,
    ),
  );
}

List<CivitaiModelRow> _withNew(List<CivitaiModelRow> have, List<CivitaiModelRow> next) {
  final ids = {for (final row in have) row.id};
  return [...have, ...next.where((row) => ids.add(row.id))];
}
