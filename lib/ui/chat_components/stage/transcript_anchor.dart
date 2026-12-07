// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/models/models.dart';

class TranscriptAnchors {
  final Map<ChatMessage, BuildContext> _rows = Map.identity();
  ChatMessage? _message;
  double _into = 0;
  int _tries = 0;

  bool get pending => _message != null;

  bool get rowLaidOut {
    final row = _message == null ? null : _rows[_message];
    return row != null && _scrollTopOf(row) != null;
  }

  void capture(ScrollController c) {
    _message = null;
    _tries = 0;
    if (!c.hasClients) return;
    double? best;
    for (final row in _rows.entries) {
      final top = _scrollTopOf(row.value);
      if (top == null) continue;
      final above = top <= c.offset;
      final better = best == null || (above ? (best > c.offset || top > best) : (best > c.offset && top < best));
      if (better) {
        best = top;
        _message = row.key;
      }
    }
    if (best != null) _into = c.offset - best;
  }

  void cancel() => _message = null;

  bool restore(ScrollController c, void Function(double to) jump) {
    final message = _message;
    if (message == null || !c.hasClients) return false;
    final row = _rows[message];
    final top = row == null ? null : _scrollTopOf(row);
    if (top != null) {
      final p = c.position;
      final to = (top + _into).clamp(p.minScrollExtent, p.maxScrollExtent);
      if ((to - c.offset).abs() <= 0.5) {
        _message = null;
        return false;
      }
      jump(to);
    }
    if (++_tries >= 6) {
      _message = null;
      return false;
    }
    return true;
  }

  static double? _scrollTopOf(BuildContext row) {
    if (!row.mounted) return null;
    final box = row.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    return viewport?.getOffsetToReveal(box, 0).offset;
  }
}

class TranscriptAnchorRow extends StatefulWidget {
  const TranscriptAnchorRow({super.key, required this.anchors, required this.message, required this.child});

  final TranscriptAnchors anchors;
  final ChatMessage message;
  final Widget child;

  @override
  State<TranscriptAnchorRow> createState() => _TranscriptAnchorRowState();
}

class _TranscriptAnchorRowState extends State<TranscriptAnchorRow> {
  @override
  void initState() {
    super.initState();
    widget.anchors._rows[widget.message] = context;
  }

  @override
  void didUpdateWidget(TranscriptAnchorRow old) {
    super.didUpdateWidget(old);
    _forget(old);
    widget.anchors._rows[widget.message] = context;
  }

  @override
  void dispose() {
    _forget(widget);
    super.dispose();
  }

  void _forget(TranscriptAnchorRow w) {
    if (identical(w.anchors._rows[w.message], context)) {
      w.anchors._rows.remove(w.message);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
