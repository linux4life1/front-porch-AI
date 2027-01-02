// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart' show ChatSlopReview;
import 'package:front_porch_ai/services/story/story.dart' show SlopCheck;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_look.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_anchor.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_auto_scroll.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_window.dart';
import 'package:front_porch_ai/ui/chat_components/widgets/generating_image_bubble.dart';
import 'package:front_porch_ai/ui/chat_components/widgets/message_jump.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_latest_button.dart';

class ChatMessageList extends StatefulWidget {
  const ChatMessageList({
    super.key,
    required this.messages,
    required this.resolveSpeaker,
    this.sessionId,
    this.controller,
    this.characterFor,
    this.chatService,
    this.bubbleKeyOf,
    this.jumpFlash,
    this.generatingImage = false,
    this.externalImagesAllowed,
    this.onRequestImagePermission,
    this.aboveBubble,
    this.belowBubble,
    this.checkProse = false,
    this.isGenerating,
    this.generatingAt,
    this.followStreamingReplies = true,
    this.replyStreaming = false,
    this.reuseBubble,
    this.themeOverrides,
    this.padding = const EdgeInsets.all(20),
    this.window,
    this.onNeedOlderHistory,
    this.moodLook = MoodLook.off,
  });

  final String? sessionId;
  final List<ChatMessage> messages;
  final ScrollController? controller;
  final (File?, Color?) Function(ChatMessage message) resolveSpeaker;
  final CharacterCard? Function(ChatMessage message)? characterFor;
  final ChatService? chatService;
  final GlobalKey Function(ChatMessage message)? bubbleKeyOf;
  final ChatMessage? jumpFlash;
  final bool generatingImage;
  final bool? externalImagesAllowed;
  final Future<bool> Function()? onRequestImagePermission;
  final Widget? Function(ChatMessage message, int index)? aboveBubble;
  final Widget? Function(ChatMessage message, int index)? belowBubble;
  final bool checkProse;
  final bool? isGenerating;
  final bool Function(int index)? generatingAt;

  final bool followStreamingReplies;

  final bool replyStreaming;
  final MessageBubble Function(MessageBubble)? reuseBubble;
  final ChatThemeOverrides? themeOverrides;

  final MoodLook moodLook;
  final EdgeInsetsGeometry padding;

  final TranscriptWindow? window;

  final Future<void> Function()? onNeedOlderHistory;

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  ScrollController? _owned;
  TranscriptWindow? _ownedWindow;
  String? _prevSession;
  String? _spanSession;
  String _spanTip = '';
  String? _spanHead;
  int _prevLen = 0;
  int _trackedFull = 0;
  String _prevTip = '';
  String? _prevHead;
  double _maxAtLastFrame = 0;
  TranscriptGrowth? _pending;
  bool _openSettled = false;
  bool _nearTop = false;
  bool _loadingOlder = false;
  bool _revealQueued = false;
  int _openPins = 0;
  bool _stickToLatest = false;
  bool _selfJump = false;
  bool _repinQueued = false;
  bool _readerScrollIntent = false;
  bool _jumpStateQueued = false;
  final ValueNotifier<bool> _showLatest = ValueNotifier(false);
  final _anchors = TranscriptAnchors();

  void _jumpSelf(ScrollController c, double to) {
    _selfJump = true;
    try {
      c.jumpTo(to);
    } finally {
      _selfJump = false;
    }
  }

  ScrollController? get _controller => widget.controller ?? _owned;
  TranscriptWindow get _window => widget.window ?? _ownedWindow!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _owned = ScrollController(keepScrollOffset: false);
    if (widget.window == null) _ownedWindow = TranscriptWindow();
    _applyWindow();
    _noteGrowth();
  }

  @override
  void dispose() {
    _showLatest.dispose();
    _owned?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatMessageList old) {
    super.didUpdateWidget(old);
    _applyWindow();
    _noteGrowth();
  }

  void _applyWindow() {
    final next = widget.messages.length;
    final tip = transcriptTipKey(widget.messages);
    final head = transcriptHeadKey(widget.messages);
    final opened = widget.sessionId != _spanSession || _trackedFull == 0;
    final prepended =
        !opened && isTranscriptPrepend(prevLen: _trackedFull, prevTip: _spanTip, nextLen: next, nextTip: tip, prevHead: _spanHead, nextHead: head);
    _window.apply(previousLength: _trackedFull, nextLength: next, opened: opened, prepended: prepended, nearTop: _openSettled && _nearTop);
    if (opened) {
      _stickToLatest = true;
      _openSettled = false;
      _openPins = 0;
      _nearTop = false;
      _readerScrollIntent = false;
    }
    _trackedFull = next;
    _spanTip = tip;
    _spanHead = head;
    _spanSession = widget.sessionId;
  }

  int get _start => _window.start.clamp(0, widget.messages.length);

  int get _end => _window.end.clamp(_start, widget.messages.length);

  void _noteGrowth() {
    final start = _start;
    final end = _end;
    if (_window.hasNewer(widget.messages.length)) _stickToLatest = false;
    final visible = start == 0 && end == widget.messages.length ? widget.messages : widget.messages.sublist(start, end);
    final tip = transcriptTipKey(visible);
    final head = transcriptHeadKey(visible);
    final kind = classifyTranscriptGrowth(
      sessionId: widget.sessionId,
      prevSession: _prevSession,
      prevLen: _prevLen,
      prevTip: _prevTip,
      nextLen: visible.length,
      nextTip: tip,
      prevHead: _prevHead,
      nextHead: head,
    );
    _prevSession = widget.sessionId;
    _prevLen = visible.length;
    _prevTip = tip;
    _prevHead = head;
    if (kind != TranscriptGrowth.other) _pending = kind;
    final c0 = _controller;
    if (kind == TranscriptGrowth.prepend && c0 != null) _anchors.capture(c0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = _controller;
      final pending = _pending;
      final anchored = pending == TranscriptGrowth.prepend && _anchors.rowLaidOut;
      _selfJump = true;
      try {
        applyTranscriptGrowth(c, pending: anchored ? null : pending, previousMax: _maxAtLastFrame);
      } finally {
        _selfJump = false;
      }
      if (pending == TranscriptGrowth.prepend) _restoreAnchor();
      if (pending == TranscriptGrowth.open) {
        _settleOpenPin();
      } else if (pending == null || pending == TranscriptGrowth.other) {
        _selfJump = true;
        try {
          followTranscriptWhileStreaming(
            c,
            followEnabled: widget.followStreamingReplies && !_window.hasNewer(widget.messages.length),
            generating: widget.replyStreaming,
            previousMax: _maxAtLastFrame,
          );
        } finally {
          _selfJump = false;
        }
        _openSettled = true;
      } else {
        _openSettled = true;
      }
      _pending = null;
      if (c != null && c.hasClients) {
        _maxAtLastFrame = c.position.maxScrollExtent;
      }
      _syncLatestButton();
    });
  }

  void _settleOpenPin() {
    final c = _controller;
    if (!mounted) return;
    if (c == null || !c.hasClients) {
      if (_openPins < 8) {
        _openPins++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _settleOpenPin();
        });
        return;
      }
      _openSettled = true;
      return;
    }
    final max = c.position.maxScrollExtent;
    if (max - c.offset > 1 && _openPins < 8) {
      _openPins++;
      _jumpSelf(c, max);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _settleOpenPin();
      });
      return;
    }
    _openPins = 0;
    _openSettled = true;
    _nearTop = false;
    _maxAtLastFrame = max;
    _syncLatestButton();
  }

  void _restoreAnchor() {
    final c = _controller;
    if (!mounted || c == null) return;
    if (!_anchors.restore(c, (to) => _jumpSelf(c, to))) {
      if (c.hasClients) _maxAtLastFrame = c.position.maxScrollExtent;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreAnchor());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _readerTookOver(PointerEvent _) {
    _readerScrollIntent = true;
    _stickToLatest = false;
  }

  void _syncLatestButton() {
    if (!mounted) return;
    final c = _controller;
    final awayFromTip = c != null && c.hasClients && c.position.hasContentDimensions && c.position.maxScrollExtent - c.offset > 12;
    _showLatest.value = widget.messages.isNotEmpty && (_window.hasNewer(widget.messages.length) || awayFromTip);
  }

  void _queueLatestButton() {
    if (_jumpStateQueued) return;
    _jumpStateQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _jumpStateQueued = false;
      _syncLatestButton();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _jumpToLatest() {
    _anchors.cancel();
    _readerScrollIntent = false;
    _stickToLatest = true;
    _nearTop = false;
    _window.revealLatest(widget.messages.length);
    setState(_noteGrowth);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = _controller;
      if (c != null && c.hasClients) _jumpSelf(c, c.position.maxScrollExtent);
      _openPins = 0;
      _settleOpenPin();
      _syncLatestButton();
    });
  }

  void _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0) return;
    _queueLatestButton();
    if (!_stickToLatest || _repinQueued) return;
    if (widget.replyStreaming && !widget.followStreamingReplies) {
      _stickToLatest = false;
      return;
    }
    _repinQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _repinQueued = false;
      final c = _controller;
      if (!mounted || !_stickToLatest || c == null || !c.hasClients) return;
      final max = c.position.maxScrollExtent;
      if ((max - c.offset).abs() > 0.5) _jumpSelf(c, max);
      _maxAtLastFrame = max;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onScroll(ScrollNotification notification) {
    if (notification.depth == 0) _queueLatestButton();
    if (notification is UserScrollNotification && notification.direction != ScrollDirection.idle && notification.depth == 0 && !_selfJump) {
      _readerScrollIntent = true;
    }
    if (notification.depth == 0 &&
        !_selfJump &&
        (notification is ScrollUpdateNotification || (notification is UserScrollNotification && notification.direction != ScrollDirection.idle))) {
      _stickToLatest = false;
      _anchors.cancel();
    }
    if (!_openSettled) return;
    if (notification.depth != 0) return;
    if (notification.metrics.axis != Axis.vertical) return;
    if (notification is! ScrollUpdateNotification && notification is! ScrollEndNotification) {
      return;
    }
    _nearTop = notification.metrics.pixels <= 64;
    if (notification is! ScrollEndNotification) return;
    if (_selfJump || _revealQueued) return;
    // Page the mounted span forward without touching the database cache.
    final atNewerEdge = notification.metrics.extentAfter <= 64;
    if (atNewerEdge && !_nearTop && _readerScrollIntent && _window.hasNewer(widget.messages.length)) {
      _readerScrollIntent = false;
      _revealQueued = true;
      _window.revealNewer(widget.messages.length);
      setState(_noteGrowth);
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealQueued = false);
      return;
    }
    if (!_nearTop || _loadingOlder) return;
    if (_window.start > 0) {
      _revealQueued = true;
      _window.revealOlder(widget.messages.length);
      setState(_noteGrowth);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _revealQueued = false;
      });
      return;
    }
    final load = widget.onNeedOlderHistory;
    if (load == null) return;
    _loadingOlder = true;
    load().whenComplete(() {
      if (mounted) _loadingOlder = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final start = _start;
    final visibleCount = _end - start;
    final scrollBehavior = ScrollConfiguration.of(context).copyWith(scrollbars: false);
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: _readerTookOver,
          onPointerSignal: _readerTookOver,
          onPointerPanZoomStart: _readerTookOver,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              _onMetrics(n);
              return false;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _onScroll(notification);
                return false;
              },
              child: ScrollConfiguration(
                behavior: scrollBehavior,
                child: Scrollbar(
                  controller: _controller,
                  interactive: true,
                  thumbVisibility: true,
                  trackVisibility: true,
                  thickness: 12,
                  radius: const Radius.circular(6),
                  notificationPredicate: (notification) => notification.depth == 0,
                  child: ListView.builder(
                    key: const ValueKey('transcript-listview'),
                    controller: _controller,
                    reverse: false,
                    primary: false,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(4000),
                    padding: widget.padding,
                    itemCount: visibleCount + (widget.generatingImage ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (widget.generatingImage && index == visibleCount) {
                        return const GeneratingImageBubble();
                      }
                      final messageIndex = start + index;
                      final msg = widget.messages[messageIndex];
                      return _row(msg, messageIndex);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 24,
          bottom: 12,
          child: TranscriptLatestButton(visible: _showLatest, onPressed: _jumpToLatest),
        ),
      ],
    );
  }

  int get _latestReply => widget.moodLook.bubblesOn ? widget.messages.lastIndexWhere((m) => !m.isUser && m.characterId != '__director__') : -1;
  Widget _row(ChatMessage msg, int index) {
    final (senderImage, senderColor) = widget.resolveSpeaker(msg);
    final above = widget.aboveBubble?.call(msg, index);
    final extra = widget.belowBubble?.call(msg, index);
    final identityKey = widget.bubbleKeyOf?.call(msg);
    final messageBubble = MessageBubble(
      key: identityKey == null ? ValueKey('bubble-$index-${msg.isUser}') : null,
      message: msg,
      characterImage: senderImage,
      index: index,
      senderColor: senderColor,
      externalImagesAllowed: widget.externalImagesAllowed,
      onRequestImagePermission: widget.onRequestImagePermission,
      character: widget.characterFor?.call(msg),
      chatService: widget.chatService,
      isGenerating: widget.generatingAt?.call(index) ?? widget.isGenerating,
      followStreamingReplies: widget.followStreamingReplies,
      themeOverrides: widget.themeOverrides,
      moodLook: widget.moodLook,
      moodFramed: index == _latestReply,
    );
    final bubble = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?above,
        index == widget.messages.length - 1 ? messageBubble : widget.reuseBubble?.call(messageBubble) ?? messageBubble,
        ?extra,
      ],
    );
    final checked = widget.checkProse && index == widget.messages.lastIndexWhere(SlopCheck.isReply);
    final row = checked ? ChatSlopReview(messages: widget.messages, streaming: widget.replyStreaming, chat: widget.chatService, child: bubble) : bubble;
    return JumpFlash(
      key: identityKey ?? ValueKey('bubble-$index-${msg.isUser}'),
      flashed: identical(msg, widget.jumpFlash),
      child: TranscriptAnchorRow(anchors: _anchors, message: msg, child: row),
    );
  }
}
