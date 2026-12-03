// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';

const String kDirectorCharacterId = '__director__';

const String kDirectingSessionKey = 'directing';

ChatMessage directorNoteMessage(String text) =>
    ChatMessage(text: text, sender: 'Director', isUser: true, characterId: kDirectorCharacterId);

bool? directingFromSessionBlob(String? json) {
  if (json == null || json.isEmpty || json == '{}') return null;
  try {
    final decoded = jsonDecode(json);
    if (decoded is! Map) return null;
    final v = decoded[kDirectingSessionKey];
    return v is bool ? v : null;
  } catch (e) {
    debugPrint('[Director] unreadable session blob: $e');
    return null;
  }
}
