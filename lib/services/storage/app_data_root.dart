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

import 'dart:io';

import 'package:path/path.dart' as p;

/// Name of the environment variable that pins the whole app data root
/// (database, libraries and folders) for dev runs and isolated tests.
const String kAppDataRootEnv = 'FRONT_PORCH_AI_DATA_DIR';

/// The dev/test override for the app data root, when set to a non-empty value.
///
/// Every reader of the root (StorageService folders, AppDatabase, the file
/// consolidator) must consult this first so an isolated run never touches the
/// user's real library.
String? devDataRootOverride([Map<String, String>? env]) {
  final value = (env ?? Platform.environment)[kAppDataRootEnv]?.trim();
  if (value == null || value.isEmpty) return null;
  return value;
}

/// Resolves the root folder that holds the database and the libraries.
///
/// Precedence: env override, then the saved root preference, then the default
/// folder under Documents.
String resolveAppDataRoot({
  required String? override,
  required String? prefRoot,
  required String docsDir,
  required String defaultRootName,
}) {
  if (override != null && override.trim().isNotEmpty) return override.trim();
  if (prefRoot != null && prefRoot.trim().isNotEmpty) return prefRoot.trim();
  return p.join(docsDir, defaultRootName);
}
