// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/services/image/comfy_url_probe.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class StudioComfyAddress extends StatefulWidget {
  const StudioComfyAddress({
    super.key,
    required this.url,
    required this.explicit,
    required this.onSave,
    this.offer,
    this.answers = comfyAnswersAt,
  });

  final String url;

  final bool explicit;

  final Future<void> Function(String url) onSave;

  final String? offer;

  final Future<bool> Function(String url) answers;

  @override
  State<StudioComfyAddress> createState() => _StudioComfyAddressState();
}

class _StudioComfyAddressState extends State<StudioComfyAddress> {
  late final TextEditingController _text = TextEditingController(text: widget.url);
  final FocusNode _focus = FocusNode();
  String? _error;
  String _status = '';
  bool _testing = false;
  String? _committed;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(StudioComfyAddress old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url && !_focus.hasFocus) _text.text = widget.url;
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _commit() async {
    final typed = _text.text.trim();
    if (typed == _committed) return;
    _committed = typed;
    if (typed.isEmpty) {
      setState(() {
        _error = null;
        _status = 'Looking for ComfyUI on this computer.';
      });
      await widget.onSave('');
      return;
    }
    final address = normalizeComfyAddress(typed);
    if (address == null) {
      setState(() => _error = 'Use a host and port, like 127.0.0.1:8188.');
      return;
    }
    setState(() => _error = null);
    if (address != widget.url || !widget.explicit) {
      await widget.onSave(address);
    }
    if (mounted) _text.text = address;
    await _test(address);
  }

  Future<void> _test(String address) async {
    setState(() {
      _testing = true;
      _status = 'Testing…';
    });
    final up = await widget.answers(address);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _status = up ? 'ComfyUI answers at $address.' : 'Nothing answers at $address. Saved anyway.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppColors.textSecondary(context);
    final offer = widget.offer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                decoration: InputDecoration(
                  labelText: 'ComfyUI address',
                  hintText: '127.0.0.1:8188',
                  helperText: widget.explicit ? null : 'Found automatically. Type one to keep it.',
                  errorText: _error,
                  isDense: true,
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
            TextButton(
              onPressed: _testing
                  ? null
                  : () {
                      final address = normalizeComfyAddress(_text.text);
                      if (address == null) {
                        setState(() => _error = 'Use a host and port, like 127.0.0.1:8188.');
                        return;
                      }
                      _test(address);
                    },
              child: const Text('Test'),
            ),
          ],
        ),
        if (_status.isNotEmpty) Text(_status, style: TextStyle(color: secondary, fontSize: 12)),
        if (offer != null)
          Row(
            children: [
              Expanded(
                child: Text('ComfyUI answers at $offer', style: TextStyle(color: secondary, fontSize: 12)),
              ),
              TextButton(
                onPressed: () {
                  _text.text = offer;
                  widget.onSave(offer);
                },
                child: const Text('Use this'),
              ),
            ],
          ),
      ],
    );
  }
}
