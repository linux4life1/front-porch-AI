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
// but WITHOUT ANY WARRANTY, without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

class StoryStageParams {
  final double temperature;
  final double topP;
  final double minP;
  final double repeatPenalty;

  const StoryStageParams({
    required this.temperature,
    required this.topP,
    required this.minP,
    required this.repeatPenalty,
  });

  static const planning = StoryStageParams(temperature: 0.35, topP: 0.9, minP: 0.05, repeatPenalty: 1.05);

  static const bible = StoryStageParams(temperature: 0.7, topP: 0.92, minP: 0.05, repeatPenalty: 1.05);

  static const prose = StoryStageParams(temperature: 0.85, topP: 0.95, minP: 0.08, repeatPenalty: 1.1);

  static const editing = StoryStageParams(temperature: 0.6, topP: 0.92, minP: 0.06, repeatPenalty: 1.08);

  static const distill = StoryStageParams(temperature: 0.3, topP: 0.9, minP: 0.05, repeatPenalty: 1.05);

  static const distillMerge = StoryStageParams(temperature: 0.2, topP: 0.9, minP: 0.05, repeatPenalty: 1.05);
}
