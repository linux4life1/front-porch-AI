// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

Directory realTempDir(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  return Directory(dir.resolveSymbolicLinksSync());
}
