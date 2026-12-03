// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the slot keeper may look after chats for the engine that is
// loaded, and how many. Decided from what the engine was given, not asked of
// it: a rule that fails here saves a call to an engine that cannot help.

import 'dart:math' as math;

import 'package:front_porch_ai/utils/utils.dart';

import 'kcpps_codec.dart';

const List<int> kKoboldKeepRecentChoices = [0, 1, 2, 3, 4];

String koboldKeepRecentLabel(int chats) => chats == 0 ? 'Off' : '$chats';

int koboldKeeperChats({required int recent, required int room}) =>
    1 + math.min(math.max(0, recent), math.max(0, room - 1));

int koboldKeeperRoom(KoboldKeeperMemory memory) => suggestSmartCacheSlots(
  promptKinds: kKoboldSaveSlots,
  slotMb: memory.slotMb,
  freeRamMb: memory.freeRamMb,
  modelRamMb: memory.modelRamMb,
).slots;

class KoboldKeeperPlan {
  const KoboldKeeperPlan.keep(this.chats) : why = null, undecided = false;
  const KoboldKeeperPlan.off(String this.why) : chats = 0, undecided = false;

  const KoboldKeeperPlan.later() : chats = 0, why = null, undecided = true;

  final int chats;

  final String? why;
  final bool undecided;

  bool get keeps => why == null && !undecided;
}

const String kKeeperFailedNote =
    "KoboldCpp's own smart cache looks after chats for this model: keeping "
    'them ready from Front Porch AI did not work with this version of '
    'KoboldCpp before.';

typedef KoboldKeeperMemory = ({int slotMb, int freeRamMb, int modelRamMb});

KoboldKeeperPlan koboldKeeperPlan({
  required bool ownEngine,
  required Map<String, dynamic>? config,
  required GGUFModelInfo? info,
  KoboldKeeperMemory? memory,
}) {
  if (!ownEngine) {
    return const KoboldKeeperPlan.off(
      'This KoboldCpp was not started by Front Porch AI, so its saved chats '
      'are left alone.',
    );
  }
  if (config == null) return const KoboldKeeperPlan.later();
  if (info == null) {
    return const KoboldKeeperPlan.off('The model could not be read, so no chats are kept ready for it.');
  }
  if (info.recurrentStateBytes > 0) {
    return const KoboldKeeperPlan.off(
      'This model cannot go back to an earlier point in a chat, so '
      "KoboldCpp's own smart cache looks after its chats.",
    );
  }
  if (_number(config['smartcache']) > 0) {
    return const KoboldKeeperPlan.off(
      "KoboldCpp's own smart cache is on for this model, so chats are left "
      'to it.',
    );
  }
  if (config['nofastforward'] == true) {
    return const KoboldKeeperPlan.off(
      'Fast forward is off here, so a saved chat could not be picked up '
      'again.',
    );
  }
  if (kcppsLeavesSwaToKobold(config) && info.hasSlidingWindow) {
    return const KoboldKeeperPlan.off(
      'This model reads the whole chat again every turn with its sliding '
      'window left as KoboldCpp has it, so saved chats would not help.',
    );
  }
  if (_number(config['parallelrequests']) > 1) {
    return const KoboldKeeperPlan.off(
      'KoboldCpp is set to answer several requests at once, so no chats are '
      'kept ready.',
    );
  }
  return KoboldKeeperPlan.keep(memory == null ? 1 : koboldKeeperRoom(memory));
}

int _number(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
