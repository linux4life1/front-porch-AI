// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/ui/story_studio/story_studio.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class SlopReview extends StatelessWidget {
  const SlopReview({super.key, required this.text, required this.findings, this.onRewrite, this.onEdit, this.speaker});

  final String text;
  final List<SlopFinding> findings;
  final ValueChanged<String>? onRewrite;
  final VoidCallback? onEdit;
  final String? speaker;

  List<TextSpan> _marked(Color color) {
    final spans = <TextSpan>[];
    var offset = 0;
    for (final f in findings) {
      spans.add(TextSpan(text: text.substring(offset, f.start)));
      spans.add(
        TextSpan(
          text: text.substring(f.start, f.end),
          style: TextStyle(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.wavy, decorationColor: color),
        ),
      );
      offset = f.end;
    }
    spans.add(TextSpan(text: text.substring(offset)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final muted = StudioType.ui(context, size: 12.5, color: StudioColors.mutedOf(context));
    final ink = StudioType.ui(context, size: 13, color: StudioColors.inkOf(context));
    final accent = StudioColors.honeyOf(context);
    final story = speaker == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (story) SelectableText.rich(TextSpan(children: _marked(accent)), style: StudioType.prose(context)) else Text('Latest reply · $speaker', style: ink),
        const SizedBox(height: 8),
        if (findings.isEmpty)
          Text('No familiar patterns found.', style: muted)
        else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: accent, width: 2)),
              color: StudioColors.raiseOf(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final f in findings)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: f.label,
                                style: ink.copyWith(fontWeight: FontWeight.w600),
                              ),
                              TextSpan(text: '  “${text.substring(f.start, f.end)}”'),
                            ],
                          ),
                          style: ink,
                        ),
                        const SizedBox(height: 3),
                        Text(f.advice, style: muted),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (story) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StoryButton.ghost('Edit text by hand', onPressed: onEdit),
                StoryButton.ghost(
                  'Suggest edits…',
                  onPressed: onRewrite == null ? null : () => onRewrite!(findings.take(3).map((f) => f.note(text)).join('\n')),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

/// The transcript owns the switch so a new row or swipe cannot reset it.
/// Only inspect the active, visible versions of this speaker's replies.
class ChatSlopReview extends StatelessWidget {
  const ChatSlopReview({super.key, required this.messages, required this.enabled, required this.onChanged});
  final List<ChatMessage> messages;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final index = messages.lastIndexWhere(SlopCheck.isReply);
    if (index < 0) return const SizedBox.shrink();
    final reply = messages[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => onChanged(!enabled),
          icon: Icon(enabled ? Icons.expand_less : Icons.expand_more, size: 16),
          label: const Text('Slop Check'),
        ),
        if (enabled) SlopReview(text: reply.displayText, findings: SlopCheck.forReply(messages, index), speaker: reply.sender),
      ],
    );
  }
}
