// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/services.dart' show ChatService, ChatServiceMessageOps, SlopPreview, SlopRerollError, SlopException;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/ui/story_studio/story_studio.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';
import 'package:front_porch_ai/ui/theme/accent_fit.dart' show contrastRatio;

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

/// The text renderer uses the original UTF-16 offsets, even when a finding
/// crosses a search highlight or roleplay style boundary.
class SlopMarks extends InheritedWidget {
  const SlopMarks({super.key, required super.child, required this.findings, required this.tap});
  final List<SlopFinding> findings;
  final GestureRecognizer Function(SlopFinding) tap;

  @override
  bool updateShouldNotify(SlopMarks oldWidget) => true;

  static (Color, Color) colors(BuildContext context, Color bubble) {
    final accent = StudioColors.amberOf(context);
    final ink = StudioColors.amberInkOf(context);
    if (contrastRatio(accent, bubble) >= 3 && contrastRatio(accent, ink) >= 4.5) return (accent, ink);
    final bg = StudioColors.bgOf(context);
    final text = StudioColors.inkOf(context);
    return contrastRatio(bg, bubble) > contrastRatio(text, bubble) ? (bg, text) : (text, bg);
  }

  static List<TextSpan> decorate(BuildContext context, List<TextSpan> spans, int offset, Color bubble) {
    final marks = context.dependOnInheritedWidgetOfExactType<SlopMarks>();
    if (marks == null || marks.findings.isEmpty) return spans;
    final (fill, ink) = colors(context, bubble);
    final out = <TextSpan>[];
    for (final span in spans) {
      final text = span.text!;
      var pos = 0;
      for (final f in marks.findings) {
        if (f.end <= offset || f.start >= offset + text.length) continue;
        final start = (f.start - offset).clamp(pos, text.length);
        final end = (f.end - offset).clamp(start, text.length);
        if (start > pos) out.add(TextSpan(text: text.substring(pos, start), style: span.style));
        out.add(
          TextSpan(
            text: text.substring(start, end),
            recognizer: marks.tap(f),
            style: (span.style ?? const TextStyle()).copyWith(
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.wavy,
              backgroundColor: fill,
              color: ink,
              decorationColor: ink,
            ),
          ),
        );
        pos = end;
      }
      if (pos < text.length) out.add(TextSpan(text: text.substring(pos), style: span.style));
      offset += text.length;
    }
    return out;
  }
}

class ChatSlopReview extends StatefulWidget {
  const ChatSlopReview({super.key, required this.messages, required this.streaming, required this.child, this.chat});
  final List<ChatMessage> messages;
  final bool streaming;
  final Widget child;
  final ChatService? chat;
  @override
  State<ChatSlopReview> createState() => _ChatSlopReviewState();
}

class _ChatSlopReviewState extends State<ChatSlopReview> {
  final _taps = <int, TapGestureRecognizer>{};
  (ChatMessage, int, int, int, String)? _selection;

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    final index = messages.lastIndexWhere(SlopCheck.isReply);
    if (index < 0) return widget.child;
    final reply = messages[index];
    final chat = widget.chat;
    final session = chat?.currentSessionId;
    final speakerKey = chat?.slopSpeakerKey(reply);
    final visible = reply.displayText;
    final swipe = reply.swipeIndex, revision = reply.editRevision;
    final exceptions = chat?.slopExceptions ?? const <SlopException>[];
    final accepted = exceptions.where((e) => speakerKey != null && e.speakerKey == speakerKey).map((e) => e.phrase);
    final findings = SlopCheck.forReply(messages, index, accepted: accepted);
    (ChatMessage, int, int, int, String) identity(SlopFinding f) =>
        (reply, reply.swipeIndex, reply.editRevision, f.start, reply.displayText.substring(f.start, f.end));
    final selected = findings.where((f) => _selection == identity(f)).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SlopMarks(
          findings: findings,
          tap: (finding) {
            final key = identity(finding);
            return _taps.putIfAbsent(finding.start, TapGestureRecognizer.new)..onTap = () => setState(() => _selection = _selection == key ? null : key);
          },
          child: widget.child,
        ),
        if (selected != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ReplyFindings(
                  key: ValueKey((_selection, reply.displayText)),
                  reply: reply,
                  findings: [selected],
                  streaming: widget.streaming,
                  onIntentional: session == null || chat == null || speakerKey == null
                      ? null
                      : (f) async {
                          if (swipe != reply.swipeIndex || revision != reply.editRevision) {
                            throw const SlopRerollError('The reply changed. Check the current reply again.');
                          }
                          await chat.markSlopIntentional(session, reply, visible, f.start, f.end);
                          if (mounted) setState(() => _selection = null);
                        },
                ),
              ),
              IconButton(tooltip: 'Close review', onPressed: () => setState(() => _selection = null), icon: const Icon(Icons.close)),
            ],
          ),
        if (exceptions.isNotEmpty && session != null && chat != null)
          ExpansionTile(
            key: ValueKey(('slop-exceptions', session)),
            dense: true,
            title: Text('Intentional phrases (${exceptions.length})', style: StudioType.ui(context, size: 12.5)),
            subtitle: const Text('Only in this chat'),
            children: [
              for (final exception in exceptions)
                ListTile(
                  dense: true,
                  title: Text(exception.phrase),
                  subtitle: Text(exception.speaker),
                  trailing: IconButton(
                    tooltip: 'Remove exception',
                    icon: const Icon(Icons.close),
                    onPressed: widget.streaming
                        ? null
                        : () async {
                            try {
                              await chat.removeSlopIntentional(session, exception.speakerKey, exception.phrase);
                              if (mounted) setState(() {});
                            } on SlopRerollError catch (e) {
                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                            }
                          },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _ReplyFindings extends StatefulWidget {
  const _ReplyFindings({super.key, required this.reply, required this.findings, required this.streaming, this.onIntentional});
  final bool streaming;
  final ChatMessage reply;
  final List<SlopFinding> findings;
  final Future<void> Function(SlopFinding)? onIntentional;

  @override
  State<_ReplyFindings> createState() => _ReplyFindingsState();
}

class _ReplyFindingsState extends State<_ReplyFindings> {
  int? _selected;
  bool _busy = false;
  bool _saving = false;
  SlopPreview? _preview;
  String? _error;
  final _choices = GlobalKey();

  Future<void> _request(SlopFinding finding, {bool apply = false, bool intentional = false}) async {
    if (_busy) return;
    final chat = context.read<ChatService>();
    final preview = _preview;
    setState(() {
      _busy = true;
      _saving = apply || intentional;
      _selected = finding.start;
      _error = null;
      if (!apply) _preview = null;
    });
    try {
      final reply = widget.reply;
      if (intentional) {
        await widget.onIntentional!(finding);
      } else if (apply) {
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
            child: Text(_saving ? 'Saving…' : 'Finding new words…', style: ink),
          )
        else
          Wrap(
            key: active ? _choices : null,
            spacing: 6,
            children: [
              if (preview != null) TextButton(onPressed: () => _request(finding, apply: true), child: const Text('Use replacement')),
              TextButton(onPressed: _busy ? null : () => _request(finding), child: Text(preview == null ? 'Reroll phrase' : 'Try again')),
              if (widget.onIntentional != null)
                TextButton(onPressed: _busy ? null : () => _request(finding, intentional: true), child: const Text('Mark as intentional')),
              if (preview != null) TextButton(onPressed: () => setState(() => _preview = null), child: const Text('Keep original')),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      SlopReview(text: widget.reply.displayText, findings: widget.findings, speaker: widget.reply.sender, actions: widget.streaming ? null : _actions);
}
