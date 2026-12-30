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
import 'package:provider/provider.dart';

import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_inbox_page.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class StoopInboxBell extends StatefulWidget {
  const StoopInboxBell({super.key});

  @override
  State<StoopInboxBell> createState() => _StoopInboxBellState();
}

class _StoopInboxBellState extends State<StoopInboxBell> {
  StoopMessageSocket? _socket;
  StreamSubscription<StoopMessage>? _sub;
  bool _inboxOpen = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthState>();
    final socket = StoopMessageSocket(() => auth.accessToken ?? '');
    _socket = socket;
    _sub = socket.onMessage.listen((m) {
      if (m.fromMod && mounted && !_inboxOpen) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('New message from a moderator'),
            persist: false,
            action: SnackBarAction(label: 'View', onPressed: _open),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _socket?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final socket = _socket;
    if (socket == null) return;
    _inboxOpen = true;
    socket.setInboxOpen(true);
    await showStoopInbox(context, socket);
    _inboxOpen = false;
    socket.setInboxOpen(false);
  }

  @override
  Widget build(BuildContext context) {
    final socket = _socket;
    return IconButton(
      tooltip: 'Messages',
      onPressed: socket == null ? null : _open,
      icon: socket == null
          ? const Icon(Icons.notifications_none_rounded)
          : ValueListenableBuilder<int>(
              valueListenable: socket.unread,
              builder: (_, count, child) => Badge(
                isLabelVisible: count > 0,
                backgroundColor: AppColors.formAccentOf(context),
                textColor: AppColors.onAccentOf(context),
                label: Text('$count', style: const TextStyle(fontWeight: FontWeight.w700)),
                child: child,
              ),
              child: const Icon(Icons.notifications_none_rounded),
            ),
    );
  }
}
