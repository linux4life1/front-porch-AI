// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class CreatorHintField extends StatefulWidget {
  final CreatorState state;
  final TextEditingController controller;
  final String hint;
  final int? maxLines;
  final int? minLines;
  final bool readOnly;
  final bool enabled;

  const CreatorHintField({
    super.key,
    required this.state,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.minLines,
    this.readOnly = false,
    this.enabled = true,
  });

  @override
  State<CreatorHintField> createState() => _CreatorHintFieldState();
}

class _CreatorHintFieldState extends State<CreatorHintField> {
  static const _saveDebounce = Duration(milliseconds: 500);

  Timer? _saveTimer;

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      widget.state.saveState();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final enabled = widget.enabled;
    return TextField(
      controller: widget.controller,
      readOnly: widget.readOnly,
      enabled: enabled,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      style: TextStyle(color: enabled ? StudioColors.inkOf(context) : StudioColors.mutedOf(context), fontSize: 14),
      onChanged: (_) {
        _saveTimer?.cancel();
        _saveTimer = Timer(_saveDebounce, state.saveState);
        state.notify();
      },
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: TextStyle(color: StudioColors.faintOf(context), fontSize: 13),
        filled: true,
        fillColor: StudioColors.bgOf(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: StudioColors.lineOf(context)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: StudioColors.lineOf(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: StudioColors.amberOf(context)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}
