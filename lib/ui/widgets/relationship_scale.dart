// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/theme.dart';

String relationshipTierName(int value) {
  if (value >= 80) return 'Soulbound';
  if (value >= 50) return 'Deep Bond';
  if (value >= 20) return 'Close';
  if (value >= 5) return 'Familiar';
  if (value >= -4) return 'Acquaintance';
  if (value >= -19) return 'Uneasy';
  if (value >= -49) return 'Estranged';
  if (value >= -79) return 'Broken';
  return 'Nemesis';
}

Color relationshipScaleColor(BuildContext context, int value) => RealismColors.feelingScaleOf(context, value);
