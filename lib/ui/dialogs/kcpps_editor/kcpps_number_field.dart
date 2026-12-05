// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'kcpps_editor_style.dart';

class KeNumberField extends StatefulWidget {
  const KeNumberField({
    super.key,
    required this.value,
    required this.keyName,
    required this.semanticLabel,
    required this.check,
    required this.onValid,
    required this.builder,
    this.width,
    this.error = false,
  });

  final int? value;
  final String keyName;
  final String semanticLabel;
  final double? width;

  final bool error;

  final String? Function(String text) check;

  final ValueChanged<String> onValid;

  final Widget Function(BuildContext context, Widget box, String? problem) builder;

  @override
  State<KeNumberField> createState() => _KeNumberFieldState();
}

class _KeNumberFieldState extends State<KeNumberField> {
  late final TextEditingController _text = TextEditingController(text: _show(widget.value));
  String? _problem;

  static String _show(int? value) => value == null ? '' : '$value';

  @override
  void didUpdateWidget(KeNumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && int.tryParse(_text.text.trim()) != widget.value) {
      _text.text = _show(widget.value);
      _problem = null;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _typed(String text) {
    final problem = widget.check(text);
    setState(() => _problem = problem);
    if (problem == null) widget.onValid(text);
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    KeBox(
      controller: _text,
      keyName: widget.keyName,
      width: widget.width,
      number: true,
      error: _problem != null || widget.error,
      semanticLabel: widget.semanticLabel,
      onChanged: _typed,
    ),
    _problem,
  );
}
