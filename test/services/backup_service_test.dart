// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/backup_service.dart';

void main() {
  final now = DateTime(2026, 6, 23, 12, 0);

  ({String path, DateTime modified}) bk(String name, int daysAgo, {int hour = 12, int minute = 0}) =>
      (path: name, modified: DateTime(2026, 6, 23, hour, minute).subtract(Duration(days: daysAgo)));

  List<({String path, DateTime modified})> fillRecentToday() => [
    for (var i = 0; i < BackupService.maxBackups; i++) bk('today$i', 0, hour: 12, minute: 0 - 30 * i),
  ];

  group('BackupService.backupsToKeep — two-tier rolling retention', () {
    test('keeps everything when there are fewer than maxBackups', () {
      final entries = [bk('a', 0, hour: 12), bk('b', 0, hour: 11), bk('c', 1)];
      final keep = BackupService.backupsToKeep(entries, now);
      expect(keep, containsAll(['a', 'b', 'c']));
    });

    test('recent tier keeps exactly the newest maxBackups (all same day)', () {
      final entries = [for (var i = 0; i < 15; i++) bk('t$i', 0, hour: 12, minute: 0 - 30 * i)];
      final keep = BackupService.backupsToKeep(entries, now);
      expect(keep.length, BackupService.maxBackups);
      for (var i = 0; i < BackupService.maxBackups; i++) {
        expect(keep, contains('t$i'));
      }
      for (var i = BackupService.maxBackups; i < 15; i++) {
        expect(keep, isNot(contains('t$i')));
      }
    });

    test('daily tier keeps one per day for the last 7 days, drops older', () {
      final entries = [...fillRecentToday(), for (var d = 1; d <= 8; d++) bk('day$d', d)];
      final keep = BackupService.backupsToKeep(entries, now);
      for (var i = 0; i < BackupService.maxBackups; i++) {
        expect(keep, contains('today$i'));
      }
      for (var d = 1; d <= 6; d++) {
        expect(keep, contains('day$d'), reason: 'day $d ago is a daily keeper');
      }
      expect(keep, isNot(contains('day7')));
      expect(keep, isNot(contains('day8')));
    });

    test('for an old day with several backups, keeps only the most recent', () {
      final entries = [...fillRecentToday(), bk('d3_evening', 3, hour: 20), bk('d3_morning', 3, hour: 8)];
      final keep = BackupService.backupsToKeep(entries, now);
      expect(keep, contains('d3_evening'));
      expect(keep, isNot(contains('d3_morning')));
    });

    test('day exactly 7 days old is dropped; 6 days old is kept', () {
      final entries = [...fillRecentToday(), bk('day6', 6), bk('day7', 7)];
      final keep = BackupService.backupsToKeep(entries, now);
      expect(keep, contains('day6'));
      expect(keep, isNot(contains('day7')));
    });

    test('future-dated backup (clock skew) is not a daily keeper', () {
      final entries = [
        bk('future', -1), // tomorrow
        ...fillRecentToday(),
        bk('day2', 2),
      ];
      final keep = BackupService.backupsToKeep(entries, now);
      expect(keep, contains('day2'));
    });
  });
}
