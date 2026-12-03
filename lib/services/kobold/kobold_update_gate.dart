// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'kobold_binary_version.dart';

enum KoboldUpdateGate { nothing, newer, tooOld }

const Duration kKoboldUpdateSnooze = Duration(days: 3);

const String kKoboldUpdateSnoozedUntilKey = 'kobold_update_snoozed_until';
const String kKoboldUpdateSnoozedVersionKey = 'kobold_update_snoozed_version';

KoboldUpdateGate koboldUpdateGate({
  required bool installed,
  required String? version,
  required String? remoteVersion,
  required bool updateAvailable,
  required bool autoCheck,
  required DateTime now,
  DateTime? snoozedUntil,
  String? snoozedVersion,
}) {
  if (!installed) return KoboldUpdateGate.nothing;
  if (KoboldBinaryVersion.tooOldProblem(version) != null) {
    return KoboldUpdateGate.tooOld;
  }
  if (!autoCheck || remoteVersion == null || !updateAvailable) {
    return KoboldUpdateGate.nothing;
  }
  final held = snoozedUntil != null && now.isBefore(snoozedUntil) && snoozedVersion == remoteVersion;
  return held ? KoboldUpdateGate.nothing : KoboldUpdateGate.newer;
}
