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

import 'package:front_porch_ai/services/chat/chat.dart';

import 'world_craft_mechanics.dart';
import 'world_places.dart';

class WorldScoutResult {
  const WorldScoutResult({
    required this.catalog,
    required this.proposed,
    this.places = const [],
    this.failure,
    this.parts = 0,
    this.partsCut = 0,
    this.revised = false,
    this.auditNotes = const [],
    this.notes = const [],
  });

  final List<String> notes;

  final WikiStudioCatalog catalog;
  final List<WorldProposedCard> proposed;

  final bool revised;
  final List<String> auditNotes;

  final int parts;

  final int partsCut;

  final String? failure;

  final List<WorldProposedPlace> places;
}
