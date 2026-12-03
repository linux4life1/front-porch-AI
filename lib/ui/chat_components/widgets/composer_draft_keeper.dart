// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/services/chat/composer_draft_store.dart';
import 'package:front_porch_ai/services/database_rebind.dart';

class ComposerDraftKeeper extends StatefulWidget {
  const ComposerDraftKeeper({
    super.key,
    required this.sessionId,
    required this.draftOwner,
    required this.fresh,
    required this.controller,
    required this.child,
  });

  final String? sessionId;

  final String? draftOwner;

  final bool fresh;

  final TextEditingController controller;

  final Widget child;

  @override
  State<ComposerDraftKeeper> createState() => _ComposerDraftKeeperState();
}

class _ComposerDraftKeeperState extends State<ComposerDraftKeeper> {
  static const _debounce = Duration(milliseconds: 500);

  late ComposerDraftStore _store;
  Timer? _debounceTimer;

  String _lastText = '';

  String? _keySessionId;
  String? _keyOwner;
  bool _keyFresh = true;

  @override
  void initState() {
    super.initState();
    _store = ComposerDraftStore(liveDatabase(context));
    _keySessionId = widget.sessionId;
    _keyOwner = widget.draftOwner;
    _keyFresh = widget.fresh;
    widget.controller.addListener(_onComposerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  @override
  void didUpdateWidget(ComposerDraftKeeper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onComposerChanged);
      widget.controller.addListener(_onComposerChanged);
      _lastText = '';
      _restore();
    }
    if (oldWidget.sessionId != widget.sessionId || oldWidget.draftOwner != widget.draftOwner) {
      _flush();
      _restore();
    } else if (oldWidget.fresh != widget.fresh) {
      _keyFresh = widget.fresh;
    }
  }

  void _onComposerChanged() {
    final text = widget.controller.text;
    if (text == _lastText) return;
    _lastText = text;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, _persist);
  }

  void _persist() {
    final owner = _keyOwner;
    if (owner == null) return;
    unawaited(
      _store
          .saveDraft(sessionId: _keySessionId, ownerKey: owner, fresh: _keyFresh, text: _lastText)
          .catchError((Object _) {}),
    );
  }

  void _flush() {
    _debounceTimer?.cancel();
    _persist();
  }

  Future<void> _restore() async {
    final sessionId = widget.sessionId;
    final owner = widget.draftOwner;
    final fresh = widget.fresh;
    _keySessionId = sessionId;
    _keyOwner = owner;
    _keyFresh = fresh;
    final carried = _lastText.isNotEmpty && widget.controller.text == _lastText;
    _lastText = '';
    if (owner == null) return;
    final String draft;
    try {
      draft = await _store.loadDraft(sessionId: sessionId, ownerKey: owner, fresh: fresh);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (widget.sessionId != sessionId || widget.draftOwner != owner) return;
    if (draft.isEmpty) {
      if (carried) {
        _lastText = '';
        widget.controller.clear();
      }
      return;
    }
    if (widget.controller.text.isNotEmpty && !carried) return;
    _lastText = draft;
    widget.controller.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    widget.controller.removeListener(_onComposerChanged);
    _flush();
    super.dispose();
  }
}
