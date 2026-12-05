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

import 'package:front_porch_ai/app_version.dart';

String toolVerdictStamp({String? engineVersion}) => '$appVersion|${engineVersion ?? ''}';

bool toolVerdictStampHolds(String kept, String now) {
  final given = _split(kept);
  final current = _split(now);
  if (given.app != current.app) return false;
  return current.engine.isEmpty || current.engine == given.engine;
}

({String app, String engine}) _split(String stamp) {
  final at = stamp.indexOf('|');
  return at < 0 ? (app: stamp, engine: '') : (app: stamp.substring(0, at), engine: stamp.substring(at + 1));
}
