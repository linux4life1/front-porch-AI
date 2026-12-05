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

const _filler = {'a', 'an', 'the', 'her', 'his', 'their', 'my', 'your', 'of'};

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), '');

Set<String> _contentTokens(String s) => _norm(s).split(' ').where((t) => t.isNotEmpty && !_filler.contains(t)).toSet();

bool isGenericClothingRef(String raw) {
  const generic = {'clothes', 'clothing', 'outfit', 'garments', 'everything', 'all'};
  final toks = _contentTokens(raw);
  return toks.isNotEmpty && toks.every(generic.contains);
}

bool isEmptyWardrobeRef(String raw) {
  const empty = {'nothing', 'none', 'nude', 'naked', 'unclothed', 'undressed', 'bare', 'empty'};
  final toks = _contentTokens(raw);
  return toks.isNotEmpty && toks.every(empty.contains);
}

bool isGenericThingsRef(String raw) {
  const generic = {'things', 'belongings', 'stuff', 'everything', 'all'};
  final toks = _contentTokens(raw);
  return toks.isNotEmpty && toks.every(generic.contains);
}

bool sameItem(String a, String b) {
  final an = _norm(a), bn = _norm(b);
  if (an.isEmpty || bn.isEmpty) return false;
  if (an == bn) return true;

  final at = _contentTokens(a), bt = _contentTokens(b);
  if (at.isEmpty || bt.isEmpty) return false;

  return at.containsAll(bt) || bt.containsAll(at);
}

Set<String> itemNameTokens(String s) => _contentTokens(s).where((t) => t.length >= 3).toSet();
