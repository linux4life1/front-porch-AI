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

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_repository.dart';

WorldRepository? worldsOrNull(BuildContext context) {
  try {
    return Provider.of<WorldRepository>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  }
}

StoryWorldBrief? storyWorldBrief(StoryProject p, WorldRepository? worlds) {
  final id = p.worldId;
  if (id == null || id.isEmpty || worlds == null) return null;
  return worldBriefFrom(worlds, id);
}

String? storyWorldLine(StoryProject p, WorldRepository? worlds) {
  final id = p.worldId;
  if (id == null || id.isEmpty) return null;
  final brief = storyWorldBrief(p, worlds);
  final name = p.worldName.trim().isEmpty ? 'a world' : p.worldName.trim();
  if (brief == null) return 'Set in $name';
  if (brief.isEmpty) {
    return worlds!.isLoading ? 'Set in $name' : 'Set in $name (no longer in the library)';
  }
  return StoryWorldSummary.of(brief).setInLine;
}

String storyWorldBriefLine(StoryWorldBrief brief) => StoryWorldSummary.of(brief).briefLine;

bool storySceneIsNewPlace(StoryProject p, StoryScene s) =>
    (p.worldId?.isNotEmpty ?? false) && s.placeId.isEmpty && s.location.trim().isNotEmpty;

class StoryWorldPick {
  const StoryWorldPick({required this.placeId, required this.worldName, required this.detail, this.fromChat = false});

  final String placeId;

  final String worldName;

  final String detail;

  final bool fromChat;
}

StoryWorldPick? storyWorldPickFor(World chosen, WorldRepository worlds, {bool fromChat = false}) {
  final start = chosen.isLocation ? chosen : startingPlaceOf(chosen, worlds.worldById);
  final brief = worldBriefFrom(worlds, start.id);
  if (brief.isEmpty) return null;
  final summary = StoryWorldSummary.of(brief);
  return StoryWorldPick(
    placeId: summary.placeId,
    worldName: summary.worldName,
    detail: summary.detail(brief),
    fromChat: fromChat,
  );
}

StoryWorldPick? storyWorldPickFromProject(StoryProject p, WorldRepository? worlds) {
  final id = p.worldId;
  if (id == null || id.isEmpty) return null;
  final place = worlds?.worldById(id);
  if (place == null || worlds == null) {
    return StoryWorldPick(
      placeId: id,
      worldName: p.worldName,
      detail: worlds == null || worlds.isLoading ? '' : 'no longer in the library',
    );
  }
  return storyWorldPickFor(place, worlds);
}
