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

const String kPcdMoodOff = 'off';
const String kPcdMoodRare = 'rare';
const String kPcdMoodSometimes = 'sometimes';

const double kPcdRateRare = 0.15;
const double kPcdRateSometimes = 0.35;

String normalizePcdMood(Object? raw) => switch (raw?.toString().trim().toLowerCase()) {
  kPcdMoodRare => kPcdMoodRare,
  kPcdMoodSometimes => kPcdMoodSometimes,
  _ => kPcdMoodOff,
};

class PcdOption {
  const PcdOption(this.key, this.label);

  final String key;
  final String label;
}

const List<PcdOption> kPcdOptions = [
  PcdOption(kPcdMoodOff, 'Off'),
  PcdOption(kPcdMoodRare, 'Rare — a grey drift after some climaxes (~15%)'),
  PcdOption(kPcdMoodSometimes, 'Sometimes — often a grey drift after (~35%)'),
];
