// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/services.dart' show ChatService, ChatServiceMessageOps, SlopPreview, SlopRerollError;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/ui/story_studio/story_studio.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class SlopReview extends StatelessWidget {
  const SlopReview({super.key, required this.text, required this.findings, this.onRewrite, this.onEdit, this.speaker, this.actions});

  final String text;
  final List<SlopFinding> findings;
  final ValueChanged<String>? onRewrite;
  final VoidCallback? onEdit;
  final String? speaker;
  final Widget Function(SlopFinding finding)? actions;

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
                        if (actions != null) actions!(f),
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

/// Chat Management owns the switch so a new row or swipe cannot reset it.
/// Only inspect the active, visible versions of this speaker's replies.
class ChatSlopReview extends StatelessWidget {
  const ChatSlopReview({super.key, required this.messages, required this.onClose});
  final List<ChatMessage> messages;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final index = messages.lastIndexWhere(SlopCheck.isReply);
    if (index < 0) return const SizedBox.shrink();
    final reply = messages[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(onPressed: onClose, icon: const Icon(Icons.expand_less, size: 16), label: const Text('Hide Slop Check')),
        _ReplyFindings(
          key: ValueKey((reply, reply.swipeIndex, reply.editRevision, reply.displayText)),
          reply: reply,
          findings: SlopCheck.forReply(messages, index),
        ),
      ],
    );
  }
}

class _ReplyFindings extends StatefulWidget {
  const _ReplyFindings({super.key, required this.reply, required this.findings});
  final ChatMessage reply;
  final List<SlopFinding> findings;

  @override
  State<_ReplyFindings> createState() => _ReplyFindingsState();
}

class _ReplyFindingsState extends State<_ReplyFindings> {
  int? _selected;
  bool _busy = false;
  SlopPreview? _preview;
  String? _error;
  final _choices = GlobalKey();

  Future<void> _request(SlopFinding finding, {bool apply = false}) async {
    if (_busy) return;
    final chat = context.read<ChatService>();
    final preview = _preview;
    setState(() {
      _busy = true;
      _selected = finding.start;
      _error = null;
      if (!apply) _preview = null;
    });
    try {
      final reply = widget.reply;
      if (apply) {
        await chat.applyPhrase(reply, preview!.id);
      } else {
        final next = await chat.rerollPhrase(reply, reply.displayText, finding.start, finding.end);
        if (mounted) _preview = next;
      }
    } on SlopRerollError catch (e) {
      _error = e.message;
      _preview = null;
    } catch (_) {
      _error = 'Could not complete this edit. Check the current reply.';
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final choices = _choices.currentContext;
          if (mounted && choices != null) {
            final position = Scrollable.maybeOf(choices)?.position;
            if (position == null) return;
            if (finding.start == widget.findings.lastOrNull?.start && position.extentAfter < position.viewportDimension / 2) {
              // Include the transcript's bottom padding, otherwise Jump to
              // latest floats on top of the last row of preview buttons.
              position.jumpTo(position.maxScrollExtent);
            } else {
              Scrollable.ensureVisible(choices, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
            }
          }
        });
      }
    }
  }

  Widget _actions(SlopFinding finding) {
    final active = _selected == finding.start;
    final preview = active ? _preview : null;
    final ink = StudioType.ui(context, size: 13, color: StudioColors.inkOf(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (active && _error != null) Text(_error!, style: ink),
        if (preview != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('“${preview.replacement}”', style: ink.copyWith(fontWeight: FontWeight.w600)),
          ),
        if (_busy && active)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(preview == null ? 'Finding new words…' : 'Saving…', style: ink),
          )
        else
          Wrap(
            key: active ? _choices : null,
            spacing: 6,
            children: [
              if (preview != null) TextButton(onPressed: () => _request(finding, apply: true), child: const Text('Use replacement')),
              TextButton(onPressed: _busy ? null : () => _request(finding), child: Text(preview == null ? 'Reroll phrase' : 'Try again')),
              if (preview != null) TextButton(onPressed: () => setState(() => _preview = null), child: const Text('Keep original')),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SlopReview(text: widget.reply.displayText, findings: widget.findings, speaker: widget.reply.sender, actions: _actions);
}
