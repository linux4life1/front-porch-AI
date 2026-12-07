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

import 'package:front_porch_ai/models/models.dart';

import 'world_ambience_section.dart';
import 'world_edit_draft.dart';

void applyDraftFields(World world, WorldEditDraft draft) {
  world.description = draft.descController.text.trim();
  world.climateEnabled = draft.climateEnabled;
  if (draft.climateEnabled) {
    world.biomeId = draft.selectedBiomeId == 'custom' ? null : draft.selectedBiomeId;
    world.biomeJson = draft.selectedBiomeId == 'custom' ? draft.customBiomeJson : null;
    world.atmosphere = draft.atmosphere;
    world.gravity = draft.gravity;
  }
  world.injectDescription = draft.injectDescription;
  world.coverImage = draft.coverImage;
  world.parentWorldId = draft.parentWorldId;
  applyAmbience(draft, world);

  world.lorebook.entries.clear();
  world.lorebook.entries.addAll(draft.editingEntries);
}
