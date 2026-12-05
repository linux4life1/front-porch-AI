// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/services/chat/pockets.dart';

class PendingItemIntro {
  final String item;
  final bool gift;
  final PocketSection section;

  final String? session;
  bool included = false;
  PendingItemIntro(this.item, {required this.gift, required this.section, required this.session});
}
