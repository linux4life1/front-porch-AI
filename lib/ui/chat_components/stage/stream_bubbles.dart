// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_window.dart';

/// Lives for one ChatSurface build. Keep the same widget for unchanged
/// messages between token ticks. Theme, search and other inherited listeners
/// still rebuild independently. A continuation can target a non-final reply.
class StreamBubbles {
  final _rows = <int, ({MessageBubble bubble, String text, int swipe, int revision})>{};

  MessageBubble reuse(MessageBubble next) {
    final msg = next.message;
    final old = _rows[next.index];
    if (old != null &&
        identical(old.bubble.message, msg) &&
        old.text == msg.text &&
        old.swipe == msg.swipeIndex &&
        old.revision == msg.editRevision &&
        old.bubble.characterImage?.path == next.characterImage?.path &&
        old.bubble.senderColor == next.senderColor &&
        old.bubble.moodFramed == next.moodFramed) {
      return old.bubble;
    }
    if (old == null && _rows.length >= 4 * kTranscriptRevealPage) _rows.remove(_rows.keys.first);
    _rows[next.index] = (bubble: next, text: msg.text, swipe: msg.swipeIndex, revision: msg.editRevision);
    return next;
  }
}
