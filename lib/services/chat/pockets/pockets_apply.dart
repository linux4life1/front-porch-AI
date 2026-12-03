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

import 'pockets_items.dart';
import 'pockets_limits.dart';
import 'pockets_names.dart';
import 'pockets_ops.dart';
import 'pockets_record.dart';

List<String> applyPocketOps(
  Pockets p,
  Iterable<PocketOpReport> ops, {
  void Function(String to, PocketItem item)? onTransfer,
  int day = 0,
  List<PocketEvent>? events,
}) {
  final receipts = <String>[];

  p.expireSetAside(day);

  int find(List<PocketItem> list, String name) => list.indexWhere((i) => sameItem(i.name, name));
  int findAside(String name) => p.setAside.indexWhere((e) => sameItem(e.item.name, name));

  void capTo(List<PocketItem> list, int max) {
    while (list.length > max) {
      list.removeAt(0);
    }
  }

  void park(PocketItem item, {required bool clothing}) {
    p.setAside.add(SetAsideItem(item, clothing: clothing, day: day));
    while (p.setAside.length > kMaxSetAside) {
      final firstClothing = p.setAside.indexWhere((e) => e.clothing);
      p.setAside.removeAt(firstClothing != -1 ? firstClothing : 0);
    }
  }

  void undressAll() {
    for (final it in p.worn) {
      park(it, clothing: true);
      receipts.add('took off: ${it.name}');
      events?.add(PocketEvent(kind: PocketOpKind.remove, item: it.name, clothing: true, bulk: true));
    }
    p.worn.clear();
    for (final it in p.carrying) {
      park(it, clothing: false);
      receipts.add('set aside: ${it.name}');
      events?.add(PocketEvent(kind: PocketOpKind.remove, item: it.name, bulk: true));
    }
    p.carrying.clear();
  }

  for (final op in ops) {
    switch (op.kind) {
      case PocketOpKind.wear:
        if (isEmptyWardrobeRef(op.item)) {
          if (p.worn.isEmpty && p.carrying.isEmpty) break;
          undressAll();
          break;
        }
        if (isGenericClothingRef(op.item)) {
          final backOn = [
            for (final e in p.setAside)
              if (e.clothing) e,
          ];
          for (final e in backOn) {
            p.setAside.remove(e);
            p.worn.add(e.item);
            receipts.add('put on: ${e.item.name}');
            events?.add(PocketEvent(kind: op.kind, item: e.item.name, clothing: true));
          }
          capTo(p.worn, kMaxWorn);
          break;
        }
        final alreadyWorn = find(p.worn, op.item);
        if (alreadyWorn != -1) {
          if (op.state.isNotEmpty && p.worn[alreadyWorn].state != op.state) {
            p.worn[alreadyWorn] = p.worn[alreadyWorn].withState(op.state);
            receipts.add('${op.item}: ${op.state}');
          }
          break;
        }
        final c = find(p.carrying, op.item);
        final s = c == -1 ? findAside(op.item) : -1;
        final item = c != -1
            ? p.carrying.removeAt(c)
            : s != -1
            ? p.setAside.removeAt(s).item
            : PocketItem.clean(op.item, state: op.state);
        p.worn.add(op.state.isEmpty ? item : item.withState(op.state));
        capTo(p.worn, kMaxWorn);
        receipts.add('put on: ${op.item}');
        events?.add(PocketEvent(kind: op.kind, item: item.name, clothing: true));

      case PocketOpKind.remove:
        if (isGenericClothingRef(op.item)) {
          undressAll();
          break;
        }
        final w = find(p.worn, op.item);
        if (w == -1) break;
        final removed = p.worn.removeAt(w);
        park(removed, clothing: true);
        receipts.add('took off: ${op.item}');
        events?.add(PocketEvent(kind: op.kind, item: removed.name, clothing: true));

      case PocketOpKind.setdown:
        if (isGenericThingsRef(op.item)) {
          for (final it in p.carrying) {
            park(it, clothing: false);
            receipts.add('set aside: ${it.name}');
            events?.add(PocketEvent(kind: op.kind, item: it.name, where: op.where));
          }
          p.carrying.clear();
          break;
        }
        final sc = find(p.carrying, op.item);
        if (sc != -1) {
          final down = p.carrying.removeAt(sc);
          park(down, clothing: false);
          receipts.add('set aside: ${op.item}');
          events?.add(PocketEvent(kind: op.kind, item: down.name, where: op.where));
          break;
        }
        final sw = find(p.worn, op.item);
        if (sw == -1) break;
        final downWorn = p.worn.removeAt(sw);
        park(downWorn, clothing: true);
        receipts.add('set aside: ${op.item}');
        events?.add(PocketEvent(kind: op.kind, item: downWorn.name, where: op.where, clothing: true));

      case PocketOpKind.pickup:
        if (find(p.carrying, op.item) != -1 || find(p.worn, op.item) != -1) {
          break;
        }
        final sa = findAside(op.item);
        final got = sa != -1 ? p.setAside.removeAt(sa).item : PocketItem.clean(op.item, state: op.state);
        p.carrying.add(op.state.isEmpty ? got : got.withState(op.state));
        capTo(p.carrying, kMaxCarrying);
        receipts.add('picked up: ${op.item}');
        events?.add(PocketEvent(kind: PocketOpKind.pickup, item: got.name));

      case PocketOpKind.drop:
      case PocketOpKind.give:
        final c = find(p.carrying, op.item);
        final w = c == -1 ? find(p.worn, op.item) : -1;
        final sa = c == -1 && w == -1 ? findAside(op.item) : -1;
        if (c == -1 && w == -1 && sa == -1) break;
        final taken = c != -1
            ? p.carrying.removeAt(c)
            : w != -1
            ? p.worn.removeAt(w)
            : p.setAside.removeAt(sa).item;
        if (op.kind == PocketOpKind.give && op.to.isNotEmpty) {
          onTransfer?.call(op.to, taken);
        }
        receipts.add(
          op.kind == PocketOpKind.give && op.to.isNotEmpty ? 'gave ${op.item} to ${op.to}' : 'dropped: ${op.item}',
        );
        events?.add(PocketEvent(kind: op.kind, item: taken.name, to: op.to, where: op.where, clothing: w != -1));

      case PocketOpKind.update:
        if (op.state.isEmpty) break;
        bool touch(List<PocketItem> list) {
          final i = find(list, op.item);
          if (i == -1) return false;
          if (list[i].state != op.state) {
            list[i] = list[i].withState(op.state);
            receipts.add('${op.item}: ${op.state}');
          }
          return true;
        }

        if (touch(p.worn) || touch(p.carrying)) break;
        final u = findAside(op.item);
        if (u == -1 || p.setAside[u].item.state == op.state) break;
        p.setAside[u] = p.setAside[u].withItem(p.setAside[u].item.withState(op.state));
        receipts.add('${op.item}: ${op.state}');

      case PocketOpKind.transform:
        if (op.state.isEmpty) break;
        bool morph(List<PocketItem> list) {
          final i = find(list, op.item);
          if (i == -1) return false;
          list[i] = PocketItem.clean(op.state);
          receipts.add('${op.item} → ${op.state}');
          return true;
        }

        if (morph(p.worn) || morph(p.carrying)) break;
        final t = findAside(op.item);
        if (t == -1) break;
        p.setAside[t] = p.setAside[t].withItem(PocketItem.clean(op.state));
        receipts.add('${op.item} → ${op.state}');
    }
  }
  return receipts;
}
