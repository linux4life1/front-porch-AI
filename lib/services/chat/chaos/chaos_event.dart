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

enum ChaosCategory {
  fortune('🎉', 'Fortune!'),
  misfortune('💀', 'Misfortune'),
  chaos('⚡', 'Chaos!'),
  wildCard('🔮', 'Wild Card'),
  slapstick('🎪', 'Slapstick!'),
  social('💬', 'Social Scene'),
  weather('🌩️', 'Change in the Air'),
  plotHook('🗝️', 'Plot Twist'),
  needs('🚽', 'Body Betrayal'),
  spicy('🌶️', 'Spicy!');

  const ChaosCategory(this.emoji, this.label);

  final String emoji;
  final String label;
}

class ChaosEvent {
  const ChaosEvent(this.category, this.text, {this.adult = false, this.desireAsserting = false});

  final ChaosCategory category;
  final String text;
  final bool adult;

  final bool desireAsserting;

  bool get needsPartner => text.contains('{{other}}');

  bool get involvesUser => text.contains('{{user}}');
}
