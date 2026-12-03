// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Primary (Setting) + Lore place slots for a chat session.

import 'package:front_porch_ai/models/world.dart';

class ChatPlaceSlots {
  final String? primaryId;

  final List<String> loreIds;

  const ChatPlaceSlots({this.primaryId, this.loreIds = const []});

  List<String> get allIds => [?primaryId, ...loreIds];

  bool get hasPrimary => primaryId != null && primaryId!.isNotEmpty;

  ChatPlaceSlots copyWith({String? primaryId, List<String>? loreIds, bool clearPrimary = false}) {
    return ChatPlaceSlots(
      primaryId: clearPrimary ? null : (primaryId ?? this.primaryId),
      loreIds: loreIds ?? this.loreIds,
    );
  }
}

ChatPlaceSlots partitionLinkedPlaces({
  required List<String> worldIds,
  required bool Function(String id) isClimateEnabled,
}) {
  String? primary;
  final lore = <String>[];
  final seen = <String>{};
  for (final id in worldIds) {
    if (id.isEmpty || !seen.add(id)) continue;
    if (primary == null && isClimateEnabled(id)) {
      primary = id;
    } else {
      lore.add(id);
    }
  }
  return ChatPlaceSlots(primaryId: primary, loreIds: lore);
}

bool primaryWorldAllowsClimate(World? primary) => primary != null && primary.climateEnabled;
