// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

class ComposerDraftScope extends InheritedWidget {
  const ComposerDraftScope({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required super.child,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  final void Function(String text) onSend;

  static ComposerDraftScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ComposerDraftScope>();

  void put(String text) {
    final draft = controller.text.trimRight();
    final idea = text.trim();
    final already = draft == idea || draft.endsWith(' $idea');
    final next = already ? draft : (draft.isEmpty ? idea : '$draft $idea');
    _setBox(next);
    focusNode.requestFocus();
  }

  void send(String text) {
    final draft = controller.text.trimRight();
    final idea = text.trim();
    if (draft == idea) {
      _setBox('');
    } else if (draft.endsWith(' $idea')) {
      _setBox(draft.substring(0, draft.length - idea.length).trimRight());
    }
    onSend(text);
  }

  void _setBox(String text) {
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  bool updateShouldNotify(ComposerDraftScope oldWidget) =>
      controller != oldWidget.controller || focusNode != oldWidget.focusNode || onSend != oldWidget.onSend;
}
