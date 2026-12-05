// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

String? readGroupStableIdFromExtensions(Map<String, dynamic>? extensions) {
  final fp = extensions?['front_porch'];
  if (fp is! Map) return null;
  final re = fp['realism_engine'];
  if (re is! Map) return null;
  final id = re['stable_id'];
  return (id is String && id.trim().isNotEmpty) ? id.trim() : null;
}

Map<String, dynamic> embedGroupStableId(Map<String, dynamic>? extensions, String? stableId) {
  final out = <String, dynamic>{...?extensions};
  final id = stableId?.trim();
  if (id == null || id.isEmpty) return out;

  final fp = out['front_porch'] is Map ? Map<String, dynamic>.from(out['front_porch'] as Map) : <String, dynamic>{};
  final re = fp['realism_engine'] is Map ? Map<String, dynamic>.from(fp['realism_engine'] as Map) : <String, dynamic>{};
  re['stable_id'] = id;
  fp['realism_engine'] = re;
  out['front_porch'] = fp;
  return out;
}
