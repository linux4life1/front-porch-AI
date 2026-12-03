// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

const kSessionOpenWindow = 24;
const kSessionOlderPage = 200;

class SessionHistoryWindow {
  int basePosition = 0;
  int epoch = 0;
  Future<void>? backfill;

  String? backfillSessionId;
  bool hasMore = false;

  bool get isBackfilling => backfill != null;

  void reset() {
    epoch++;
    backfill = null;
    backfillSessionId = null;
    basePosition = 0;
    hasMore = false;
  }
}

int persistMessagePosition({required int base, required int index}) => base + index;

List<int> persistTipCite({required int base, required int length}) =>
    length <= 0 ? const [] : [persistMessagePosition(base: base, index: length - 1)];
