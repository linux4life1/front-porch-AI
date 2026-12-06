// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../../models/chat_message.dart';

final _identities = Expando<int>();
var _nextIdentity = 0;

String? messageSpeechRef(String? session, ChatMessage message) {
  if (session == null || message.isUser || message.isStatusBanner || message.isScenarioProse || message.isDirectorNarration) return null;
  final id = _identities[message] ??= ++_nextIdentity;
  return '$session/$id/${message.swipeIndex}/${message.editRevision}';
}
