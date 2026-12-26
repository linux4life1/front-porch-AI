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

String waifuContextBarLabel({required int used, required int budget, required bool fromApi}) {
  if (used == 0 && !fromApi) return '— / $budget';
  return '${fromApi ? '' : '≈ '}$used / $budget';
}

String studioTokenCount(int n) {
  if (n < 10000) return '$n';
  final unit = n >= 1000000 ? 1000000 : 1000;
  // Truncate so a nearly full window never rounds up to the next unit.
  final tenths = n * 10 ~/ unit;
  return '${tenths ~/ 10}${tenths % 10 == 0 ? "" : ".${tenths % 10}"}${unit == 1000 ? "K" : "M"}';
}
