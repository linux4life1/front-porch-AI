// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';

class OpenChatEnv {
  OpenChatEnv._();

  static const String name = String.fromEnvironment('OPEN_CHAT');

  static bool get enabled => name.isNotEmpty;

  static CharacterCard? findOneToOneCard(Iterable<CharacterCard> cards, {required String name}) {
    if (name.isEmpty) return null;
    for (final c in cards) {
      if (c.name == name) return c;
    }
    return null;
  }

  static String? mostRecentSessionId(List<Map<String, dynamic>> sessions) {
    if (sessions.isEmpty) return null;
    final id = sessions.first['id'];
    return id is String && id.isNotEmpty && id != '__new__' ? id : null;
  }
}
