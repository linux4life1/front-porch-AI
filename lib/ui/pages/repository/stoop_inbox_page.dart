// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_notifications_tab.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

Future<void> showStoopInbox(BuildContext context, StoopMessageSocket socket) {
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoopInboxPage(socket: socket)));
}

class StoopInboxPage extends StatefulWidget {
  final StoopMessageSocket socket;
  const StoopInboxPage({super.key, required this.socket});

  @override
  State<StoopInboxPage> createState() => _StoopInboxPageState();
}

class _StoopInboxPageState extends State<StoopInboxPage> with SingleTickerProviderStateMixin {
  final _api = BackporchApi();
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<StoopMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _modTyping = false;
  String? _error;

  List<StoopMessage> get _notices => _messages.where((m) => m.isSystem).toList();
  List<StoopMessage> get _chat => _messages.where((m) => !m.isSystem).toList();

  StreamSubscription<StoopMessage>? _msgSub;
  StreamSubscription<bool>? _typingSub;
  Timer? _typingHide; // safety: hide the indicator if a "stopped" event is lost
  Timer? _typingDebounce; // stop sending "typing" after the user pauses
  bool _sentTyping = false;

  @override
  void initState() {
    super.initState();
    _load();
    _msgSub = widget.socket.onMessage.listen(_onIncoming);
    _typingSub = widget.socket.onModTyping.listen(_onModTyping);
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _typingSub?.cancel();
    _typingHide?.cancel();
    _typingDebounce?.cancel();
    if (_sentTyping) widget.socket.sendTyping(false);
    _tabs.dispose();
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _token => context.read<AuthState>().accessToken ?? '';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final msgs = await _api.myMessages(_token);
      await _api.markMessagesRead(_token); // opening the inbox clears the badge
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _loading = false;
      });
      _jumpToBottom();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Couldn’t load your messages.';
          _loading = false;
        });
      }
    }
  }

  void _onIncoming(StoopMessage m) {
    if (!mounted) return;
    if (_messages.any((x) => x.id == m.id)) return; // already shown
    setState(() {
      _messages = [..._messages, m];
      if (m.fromMod && !m.isSystem) _modTyping = false; // a reply ends typing
    });
    if (m.fromMod) _api.markMessagesRead(_token); // keep the badge clear
    if (!m.isSystem) _jumpToBottom();
  }

  void _onModTyping(bool isTyping) {
    if (!mounted) return;
    setState(() => _modTyping = isTyping);
    _typingHide?.cancel();
    if (isTyping) {
      _typingHide = Timer(const Duration(seconds: 6), () => mounted ? setState(() => _modTyping = false) : null);
    }
  }

  KeyEventResult _handleComposerKey(FocusNode node, KeyEvent event) {
    final isEnter = event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (event is KeyDownEvent && isEnter && !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onComposerChanged(String _) {
    if (!_sentTyping) {
      widget.socket.sendTyping(true);
      _sentTyping = true;
    }
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      widget.socket.sendTyping(false);
      _sentTyping = false;
    });
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty || _sending) return;
    _typingDebounce?.cancel();
    if (_sentTyping) {
      widget.socket.sendTyping(false);
      _sentTyping = false;
    }
    setState(() => _sending = true);
    try {
      final m = await _api.sendMessage(_token, body);
      if (!mounted) return;
      setState(() {
        if (!_messages.any((x) => x.id == m.id)) {
          _messages = [..._messages, m];
        }
        _reply.clear();
        _sending = false;
      });
      _jumpToBottom();
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t send. Try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: stoopBg0(context),
      appBar: AppBar(
        backgroundColor: stoopBg0(context),
        foregroundColor: stoopCream(context),
        elevation: 0,
        shape: Border(bottom: BorderSide(color: stoopBorder(context))),
        title: Text('Inbox', style: stoopDisplay(context, size: 19)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: stoopAmberText(context),
          unselectedLabelColor: stoopMute(context),
          indicatorColor: AppColors.stoopAmber,
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(text: 'Notifications'),
            Tab(text: 'Moderator chat'),
          ],
        ),
      ),
      body: _loading
          ? const StoopLamp()
          : _error != null
          ? stoopEmpty(context, glyph: '🌙', title: _error!)
          : TabBarView(
              controller: _tabs,
              children: [
                StoopNotificationsTab(notices: _notices),
                Column(
                  children: [
                    Expanded(child: _chatBody()),
                    if (_modTyping) _typingIndicator(),
                    _composer(),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _chatBody() {
    final chat = _chat;
    if (chat.isEmpty) {
      return stoopEmpty(
        context,
        glyph: '💬',
        title: 'No messages yet',
        body:
            'Questions about a review or the rules? The moderation team '
            'reads this thread — you can write to them right here.',
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemCount: chat.length,
      itemBuilder: (_, i) => _bubble(chat[i]),
    );
  }

  Widget _bubble(StoopMessage m) {
    final mine = !m.fromMod;
    final bg = mine ? stoopAmberSoft(context) : stoopCard2(context);
    final hairline = mine ? AppColors.stoopAmber.withValues(alpha: 0.3) : stoopBorder(context);
    final fg = mine ? stoopCream(context) : stoopCream2(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 360),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'MODERATOR',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: stoopFaint(context),
                  ),
                ),
              ),
            if (m.character != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('re: ${m.character!.name}', style: TextStyle(fontSize: 11, color: stoopTealText(context))),
              ),
            Text(m.body, style: TextStyle(color: fg, height: 1.35)),
          ],
        ),
      ),
    );
  }

  Widget _typingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: stoopCard2(context),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: stoopBorder(context)),
        ),
        child: _TypingDots(color: stoopMute(context)),
      ),
    );
  }

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: stoopBg0(context),
        border: Border(top: BorderSide(color: stoopBorder(context))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Focus(
              onKeyEvent: _handleComposerKey,
              child: TextField(
                controller: _reply,
                minLines: 1,
                maxLines: 4,
                onChanged: _onComposerChanged,
                style: TextStyle(color: stoopCream(context)),
                decoration: stoopInput(context, 'Write a message…'),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _sending ? null : _send,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.stoopAmber,
              foregroundColor: AppColors.stoopAmberInk,
            ),
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.stoopAmberInk),
                  )
                : const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  final Color color;
  const _TypingDots({required this.color});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final t = (_c.value - i * 0.2) % 1.0;
          final op = (0.3 + 0.7 * (1 - (t - 0.5).abs() * 2)).clamp(0.3, 1.0);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Opacity(
              opacity: op,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
              ),
            ),
          );
        }),
      ),
    );
  }
}
