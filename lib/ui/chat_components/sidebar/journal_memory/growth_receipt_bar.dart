// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';

/// The live trait and its entry in Past use the same message links.
class GrowthReceiptBar extends StatefulWidget {
  const GrowthReceiptBar({
    required super.key,
    required this.positions,
    required this.color,
    required this.meter,
    required this.onJumpToMessage,
  });

  final List<int> positions;
  final Color color;
  final double? meter;
  final ValueChanged<int>? onJumpToMessage;

  @override
  State<GrowthReceiptBar> createState() => _GrowthReceiptBarState();
}

class _GrowthReceiptBarState extends State<GrowthReceiptBar> {
  static const _limit = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final positions = widget.positions;
    final more = positions.length - _limit;
    final open = _expanded && more > 0;
    final jump = widget.onJumpToMessage;
    final meter = widget.meter;
    final bar = meter == null
        ? const SizedBox.shrink()
        : ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: meter.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: AppColors.borderOf(context)
                  .withValues(alpha: 0.4),
              valueColor: AlwaysStoppedAnimation(widget.color),
            ),
          );
    final links = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final pos in open ? positions : positions.take(_limit))
          _chip('#${pos + 1}', jump == null ? null : () => jump(pos)),
        if (more > 0)
          Semantics(
            expanded: open,
            button: true,
            child: Tooltip(
              message: open
                  ? 'Show fewer messages'
                  : 'Show all ${positions.length} messages',
              child: _chip(
                open ? 'Show less' : '+$more',
                () => setState(() => _expanded = !open),
              ),
            ),
          ),
      ],
    );
    if (open) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (meter != null) ...[bar, const SizedBox(height: 5)],
          links,
        ],
      );
    }
    if (positions.isEmpty) return bar;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(child: bar),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (constraints.maxWidth - 8).clamp(0.0, double.infinity),
            ),
            child: links,
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, VoidCallback? onTap) {
    final radius = BorderRadius.circular(4);
    return InkWell(
      borderRadius: radius,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: 0.12),
          borderRadius: radius,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: widget.color,
            ),
          ),
        ),
      ),
    );
  }
}
