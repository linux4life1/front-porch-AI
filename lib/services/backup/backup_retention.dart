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

import 'package:front_porch_ai/services/backup/restore_applier.dart';

class BackupRetention {
  BackupRetention._();

  static const int maxBackups = 10;

  static const int dailyRetentionDays = 7;

  static const int maxSafetyCopies = 3;

  static Set<String> toDrop(List<({String path, DateTime modified})> backupsNewestFirst, DateTime now) {
    final safety = [
      for (final b in backupsNewestFirst)
        if (RestoreApplier.isSafetyCopy(b.path)) b.path,
    ];
    final snapshots = [
      for (final b in backupsNewestFirst)
        if (!RestoreApplier.isSafetyCopy(b.path)) b,
    ];
    final keep = snapshots.length <= maxBackups ? {for (final b in snapshots) b.path} : toKeep(snapshots, now);
    return {
      for (final b in snapshots)
        if (!keep.contains(b.path)) b.path,
      ...safety.skip(maxSafetyCopies),
    };
  }

  static Set<String> toKeep(List<({String path, DateTime modified})> backupsNewestFirst, DateTime now) {
    final keep = <String>{};

    for (var i = 0; i < backupsNewestFirst.length && i < maxBackups; i++) {
      keep.add(backupsNewestFirst[i].path);
    }

    final todayMidnight = DateTime(now.year, now.month, now.day);
    final seenDays = <String>{};
    for (final b in backupsNewestFirst) {
      final mod = b.modified;
      final day = DateTime(mod.year, mod.month, mod.day);
      final ageDays = todayMidnight.difference(day).inDays;
      if (ageDays < 0 || ageDays >= dailyRetentionDays) {
        continue; // future-dated (clock skew) or older than the rolling week
      }
      if (seenDays.add('${day.year}-${day.month}-${day.day}')) {
        keep.add(b.path); // most-recent backup of this day
      }
    }

    return keep;
  }
}
