// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 6: the scene-move offer assembled once per clock call. Lives in
// its own file so the Realism graph's core wiring stays under the
// 500-line ratchet and so the shape (which places are eligible, how the
// label reads) is testable without a ChatService.

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_chain.dart';

List<({String id, String label})>? buildScenePlaceOffer({
  required bool enabled,
  required String? primaryId,
  required WorldRepository repo,
  required bool Function(String id) isDeclined,
}) {
  if (!enabled || primaryId == null) return null;
  final setting = repo.worldById(primaryId);
  if (setting == null) return null;
  final offer = [
    for (final p in reachablePlaces(setting, repo.placeWorlds, repo.worldById))
      if (p.id != setting.id && !isDeclined(p.id))
        (
          id: p.id,
          label: p.parentWorldId == null
              ? p.name
              : '${p.name} · inside '
                    '${repo.worldById(p.parentWorldId!)?.name ?? '?'}',
        ),
  ];
  return offer.isEmpty ? null : offer;
}
