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

import 'package:front_porch_ai/ui/theme/theme.dart';

import 'sidebar_tokens.dart';

class PorchAccordion extends StatefulWidget {
  final String id;
  final String emoji;
  final String title;

  final String? subtitle;

  final Color accent;

  final Widget? trailing;

  final Widget? dragHandle;

  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;
  final Widget child;

  final Key? headerKey;

  const PorchAccordion({
    super.key,
    required this.id,
    required this.emoji,
    required this.title,
    this.subtitle,
    required this.accent,
    this.trailing,
    this.dragHandle,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    required this.child,
    this.headerKey,
  });

  @override
  State<PorchAccordion> createState() => PorchAccordionState();
}

class PorchAccordionState extends State<PorchAccordion> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    widget.onExpansionChanged?.call(_expanded);
  }

  void expand() {
    if (_expanded) return;
    setState(() => _expanded = true);
    widget.onExpansionChanged?.call(true);
  }

  void collapse() {
    if (!_expanded) return;
    setState(() => _expanded = false);
    widget.onExpansionChanged?.call(false);
  }

  bool get isExpanded => _expanded;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: SidebarTokens.sectionGap),
      child: Material(
        color: AppColors.cardOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: AppCorners.of(context).circular(SidebarTokens.cardRadius),
          side: BorderSide(
            color: _expanded ? accent.withValues(alpha: 0.25) : AppColors.borderOf(context).withValues(alpha: 0.15),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: widget.headerKey,
              onTap: _toggle,
              borderRadius: AppCorners.of(context).circular(SidebarTokens.cardRadius),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.dragHandle != null)
                      GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: widget.dragHandle!),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.25 : 0.0,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(Icons.chevron_right, size: 16, color: AppColors.iconSecondary(context)),
                    ),
                    const SizedBox(width: 4),
                    Text(widget.emoji, style: const TextStyle(fontSize: 13)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, titleConstraints) {
                          final titleMax = titleConstraints.maxWidth;
                          return Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: titleMax),
                                child: Text(
                                  widget.title,
                                  softWrap: true,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: AppColors.textPrimary(context),
                                  ),
                                ),
                              ),
                              if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: titleMax),
                                  child: Text(
                                    widget.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context)),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    if (widget.trailing != null)
                      GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: widget.trailing!),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Divider(height: 1, thickness: 1, color: accent.withValues(alpha: 0.2)),
                        Padding(padding: SidebarTokens.bodyPadding.copyWith(top: 10), child: widget.child),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
