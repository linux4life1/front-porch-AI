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

import 'package:front_porch_ai/services/services.dart';

import 'creator_state.dart';

extension CreatorPersonaSeed on CreatorState {
  void applyPersonaSeed(PersonaCharacterSeed seed) {
    persistDraft = false;
    resetAllFields();
    creatorMode = CreatorMode.quick;
    nameController.text = seed.name;
    conceptController.text = seed.aiConcept;
    quickScenarioController.clear();
    selectedPersonaId = '';
    realismBirthday = seed.birthday;
    portraitSourcePath = seed.portraitPath;
    notify();
  }
}
