// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

int? nvidiaFreeMb(String out, {int? gpuId}) {
  final cards = [
    for (final line in out.trim().split('\n')) int.tryParse(RegExp(r'\d+').firstMatch(line)?.group(0) ?? ''),
  ].whereType<int>().toList();
  if (cards.isEmpty) return null;
  if (gpuId != null && gpuId >= 0 && gpuId < cards.length) return cards[gpuId];
  return cards.reduce((a, b) => a > b ? a : b);
}

int? meminfoAvailableMb(String text) {
  final kb = RegExp(r'^MemAvailable:\s+(\d+)', multiLine: true).firstMatch(text);
  return kb == null ? null : int.parse(kb.group(1)!) ~/ 1024;
}

int? vmStatAvailableMb(String text) {
  final page = int.tryParse(RegExp(r'page size of (\d+) bytes').firstMatch(text)?.group(1) ?? '');
  if (page == null) return null;
  int pages(String name) =>
      int.tryParse(RegExp('^Pages $name:\\s+(\\d+)', multiLine: true).firstMatch(text)?.group(1) ?? '') ?? 0;
  final available = pages('free') + pages('inactive') + pages('speculative') + pages('purgeable');
  return available * page ~/ (1024 * 1024);
}

int? amdFreeMb({required String totalBytes, required String usedBytes}) {
  final total = int.tryParse(totalBytes.trim());
  final used = int.tryParse(usedBytes.trim());
  if (total == null || used == null || total <= 0) return null;
  return (total - used).clamp(0, total) ~/ (1024 * 1024);
}

int? amdChosenFreeMb(List<int?> cardsFree, {int? gpuId}) {
  if (gpuId != null && gpuId >= 0 && gpuId < cardsFree.length) {
    final chosen = cardsFree[gpuId];
    if (chosen != null) return chosen;
  }
  final cards = cardsFree.whereType<int>();
  return cards.isEmpty ? null : cards.reduce((a, b) => a > b ? a : b);
}

int? windowsFreeMb(String out) {
  final kb = int.tryParse(out.trim());
  return kb == null ? null : kb ~/ 1024;
}
