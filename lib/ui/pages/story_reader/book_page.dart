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

import 'package:flutter/material.dart';

const TextStyle kStoryProseStyle = TextStyle(fontFamily: 'Georgia', fontSize: 15, height: 1.75, letterSpacing: 0.2);

enum BookPageType { title, actTitle, prose, end }

class BookPage {
  final BookPageType type;
  final String title;
  final String? subtitle;
  final String body;
  final int? actIndex;
  final int? sceneIndex;

  const BookPage({
    required this.type,
    required this.title,
    this.subtitle,
    required this.body,
    this.actIndex,
    this.sceneIndex,
  });
}
