// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'gguf_model_info.dart';
import 'kobold_memory_rules.dart';

double smartCacheSlotBytes(GGUFModelInfo info, {required int tokens, double sizeFactor = 1.0}) {
  final perToken = (info.kvLayers ?? const <GGUFKvLayer>[]).fold(0, (sum, l) => sum + l.bytesPerCell);
  final rows = info.kvLayers == null ? info.kvBytesPerToken : perToken;
  return rows * tokens * sizeFactor + info.recurrentStateBytes;
}

int smartCacheSlotMb(GGUFModelInfo info, {required int contextSize, double sizeFactor = 1.0}) =>
    toMibCeil(smartCacheSlotBytes(info, tokens: contextSize, sizeFactor: sizeFactor));

int koboldSmartCacheSlots({
  required int asked,
  required bool recurrent,
  required bool fastForward,
  required bool contextShift,
}) {
  if (!fastForward) return 0;
  final limit = asked <= 1 ? 5 : asked;
  if (recurrent && contextShift) return limit + 1 + (limit >= 4 ? 1 : 0);
  return asked > 0 ? limit : 0;
}

enum SmartCacheLimit { promptKinds, memory, noRoom }

const int _reserveMb = 2048;

const int kKoboldSmartCacheMaxSlots = 20;

const int kKoboldSaveSlots = 5;

({int slots, SmartCacheLimit limit}) suggestSmartCacheSlots({
  required int promptKinds,
  required int slotMb,
  required int freeRamMb,
  required int modelRamMb,
}) {
  final room = freeRamMb - modelRamMb - _reserveMb;
  final wanted = promptKinds.clamp(0, kKoboldSmartCacheMaxSlots);
  final fit = room <= 0 ? 0 : (slotMb <= 0 ? wanted : room ~/ slotMb);
  if (fit <= 0) return (slots: 0, limit: SmartCacheLimit.noRoom);
  return fit < wanted
      ? (slots: fit, limit: SmartCacheLimit.memory)
      : (slots: wanted, limit: SmartCacheLimit.promptKinds);
}

({int asked, bool contextShift}) koboldSmartCacheSetting({required int slots, required bool recurrent}) {
  int total(int asked) => koboldSmartCacheSlots(asked: asked, recurrent: true, fastForward: true, contextShift: true);
  if (!recurrent) return (asked: slots < 2 ? 0 : slots, contextShift: true);
  if (slots < total(2)) {
    return (asked: slots < 2 ? 0 : 2, contextShift: false);
  }
  var asked = 2;
  while (asked < kKoboldSmartCacheMaxSlots && total(asked + 1) <= slots) {
    asked++;
  }
  return (asked: asked, contextShift: true);
}
