// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';

Map<String, Set<String>> _parseRepairList(String source) {
  final start = source.indexOf('kSchemaRepairColumns = {');
  expect(start, greaterThan(0), reason: 'kSchemaRepairColumns literal not found');
  var depth = 0;
  var end = start;
  for (var i = source.indexOf('{', start); i < source.length; i++) {
    if (source[i] == '{') depth++;
    if (source[i] == '}') {
      depth--;
      if (depth == 0) {
        end = i;
        break;
      }
    }
  }
  final block = source.substring(start, end);
  final tableLine = RegExp(r"^\s*'(\w+)':\s*\[");
  final colEntry = RegExp("['\"]([a-z_]+) [A-Z]");
  final out = <String, Set<String>>{};
  String? current;
  for (final line in block.split('\n')) {
    final t = tableLine.firstMatch(line);
    if (t != null) {
      current = t.group(1);
      out[current!] = <String>{};
      continue;
    }
    if (current == null) continue;
    for (final c in colEntry.allMatches(line)) {
      out[current]!.add(c.group(1)!);
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every ladder-added column of a repaired table is in the repair list', () async {
    final ladderFiles = Directory('lib/database')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'database\.migrations(\.\w+)?\.dart$').hasMatch(f.path))
        .toList();
    expect(ladderFiles.length, greaterThan(1));
    final ladder = [for (final f in ladderFiles) await f.readAsString()].join('\n');
    final repairSource = await File('lib/database/schema_repair_columns.dart').readAsString();

    final repaired = _parseRepairList(repairSource);
    expect(repaired.keys, contains('sessions'));
    expect(repaired.keys, contains('characters'));

    final db = AppDatabase.forTesting();
    final live = <String, Set<String>>{
      for (final t in db.allTables) t.actualTableName: t.$columns.map((c) => c.name).toSet(),
    };
    await db.close();

    final missing = <String>[];
    for (final m in RegExp(r'ALTER TABLE (\w+) ADD COLUMN (\w+)').allMatches(ladder)) {
      final table = m.group(1)!;
      final column = m.group(2)!;
      final covered = repaired[table];
      if (covered == null) continue; // repair does not claim this table
      if (!(live[table]?.contains(column) ?? false)) continue;
      if (!covered.contains(column)) missing.add('$table.$column');
    }

    expect(missing, isEmpty, reason: 'these columns can never be healed after a swallowed ALTER');
  });
}
