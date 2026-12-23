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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// True when [text] has something a person would paste. Image-only and
/// whitespace-only bubbles hide Copy.
bool messageHasCopyableText(String text) => text.trim().isNotEmpty;

/// One-click copy of a chat message's raw swipe text. Stays tappable while
/// another reply is generating; the clipboard write does not touch chat state.
class MessageCopyButton extends StatefulWidget {
  const MessageCopyButton({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  State<MessageCopyButton> createState() => _MessageCopyButtonState();
}

class _MessageCopyButtonState extends State<MessageCopyButton> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!messageHasCopyableText(widget.text)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const Key('copy-message'),
      icon: Icon(
        _copied ? Icons.check : Icons.content_copy,
        size: 16,
        color: widget.color,
      ),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      tooltip: _copied ? 'Copied' : 'Copy message',
      onPressed: _copy,
    );
  }
}
