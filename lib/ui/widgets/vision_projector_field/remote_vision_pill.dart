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

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'vision_status_pill.dart';

class RemoteVisionPill extends StatefulWidget {
  final String apiUrl;
  final String apiKey;
  final String modelName;

  const RemoteVisionPill({super.key, required this.apiUrl, required this.apiKey, required this.modelName});

  @override
  State<RemoteVisionPill> createState() => _RemoteVisionPillState();
}

class _RemoteVisionPillState extends State<RemoteVisionPill> {
  VisionSupport? _support;
  bool _loading = false;

  bool get _isMetadataProvider => isCapabilityMetadataProviderUrl(widget.apiUrl);

  @override
  void initState() {
    super.initState();
    if (widget.modelName.isNotEmpty && _isMetadataProvider) _resolve();
  }

  @override
  void didUpdateWidget(RemoteVisionPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modelName != widget.modelName || oldWidget.apiUrl != widget.apiUrl) {
      _support = null;
      if (widget.modelName.isNotEmpty && _isMetadataProvider) _resolve();
    }
  }

  Future<void> _resolve({bool again = false}) async {
    setState(() {
      _loading = true;
    });
    final resolver = VisionSupportResolver.instance;
    final support = await (again ? resolver.recheckRemote : resolver.resolveRemote)(
      apiUrl: widget.apiUrl,
      apiKey: widget.apiKey,
      modelName: widget.modelName,
    );
    if (!mounted) return;
    setState(() {
      _support = support;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.modelName.isEmpty) return const SizedBox.shrink();

    if (_loading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.iconSecondary(context)),
          ),
          const SizedBox(width: 8),
          Text('Checking vision…', style: TextStyle(fontSize: 12, color: AppColors.textTertiary(context))),
        ],
      );
    }

    final support = _support;
    final firm = support != null && support.source != VisionSource.unknown;
    final button = TextButton.icon(
      onPressed: support == null ? _resolve : () => _resolve(again: true),
      icon: Icon(Icons.visibility_outlined, size: 16, color: AppColors.iconSecondary(context)),
      label: Text(
        support == null ? 'Check vision support' : (firm ? 'Check again' : 'Retry check'),
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context)),
      ),
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (support != null) ...[visionStatusPill(context, support), const SizedBox(width: 8)],
        if (firm)
          Tooltip(
            message:
                'Ask the server again, for example after restarting it '
                'with a different model or vision file.',
            child: button,
          )
        else
          button,
      ],
    );
  }
}
