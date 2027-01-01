// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Match the Material theme used by the app shell and its inherited widgets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/chat/chat.dart'
    show VisibleFeeling, moodIntensityRank, moodIntensityWord;
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class InnerLifeRow extends StatefulWidget {
  const InnerLifeRow({
    super.key,
    required this.feelings,
    required this.enabled,
    required this.onChanged,
  });
  final List<VisibleFeeling>? feelings;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  State<InnerLifeRow> createState() => _InnerLifeRowState();
}

class _InnerLifeRowState extends State<InnerLifeRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.formAccentOf(context);
    final feelings = widget.enabled ? widget.feelings : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: feelings != null,
                expanded: feelings == null ? null : _expanded,
                child: InkWell(
                  onTap: feelings == null
                      ? null
                      : () => setState(() => _expanded = !_expanded),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 24),
                    child: Row(
                      children: [
                        if (feelings != null) ...[
                          AnimatedRotation(
                            turns: _expanded ? 0.25 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: AppColors.iconSecondary(context),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Icon(
                          Icons.psychology_outlined,
                          size: 15,
                          color: accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Inner Life',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              label: 'Inner Life for this character',
              child: SizedBox(
                height: 24,
                child: FittedBox(
                  child: Switch(
                    value: widget.enabled,
                    activeThumbColor: accent,
                    onChanged: widget.onChanged,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_expanded && feelings != null && feelings.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 20, top: 4),
            child: Text(
              'No other feelings right now.',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary(context),
              ),
            ),
          ),
        if (_expanded && feelings != null)
          for (final feeling in feelings) _FeelingRow(feeling),
      ],
    );
  }
}

class _FeelingRow extends StatelessWidget {
  const _FeelingRow(this.feeling);
  final VisibleFeeling feeling;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.formAccentOf(context);
    final secondary = AppColors.textSecondary(context);
    final detail = TextStyle(fontSize: 11, color: secondary);
    return Padding(
      padding: const EdgeInsets.only(left: 20, top: 6, bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(
                feeling.name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    feeling.open
                        ? Icons.lock_open_outlined
                        : Icons.lock_outline,
                    size: 12,
                    color: secondary,
                  ),
                  const SizedBox(width: 4),
                  Text(feeling.disclosure, style: detail),
                ],
              ),
            ],
          ),
          const SizedBox(height: 3),
          _Strength(feeling.level, feeling.strength),
          const SizedBox(height: 2),
          Text(feeling.explanation, style: detail.copyWith(height: 1.4)),
        ],
      ),
    );
  }
}

class MoodBar extends StatelessWidget {
  const MoodBar({super.key, required this.label, required this.intensity});
  final String label, intensity;

  @override
  Widget build(BuildContext context) {
    final mood = label.trim().replaceAll('_', ' ');
    if (mood.isEmpty) return const SizedBox.shrink();
    final rank = moodIntensityRank(intensity);
    final word = moodIntensityWord(rank);
    final accent = AppColors.formAccentOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.mood, size: 14, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Mood: ${mood[0].toUpperCase()}${mood.substring(1)}',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          _Strength(
            rank,
            word.isEmpty ? '—' : word[0].toUpperCase() + word.substring(1),
          ),
        ],
      ),
    );
  }
}

class _Strength extends StatelessWidget {
  const _Strength(this.level, this.strength);
  final int level;
  final String strength;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.formAccentOf(context);
    final detail = TextStyle(
      fontSize: 11,
      color: AppColors.textSecondary(context),
    );
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: i < level ? accent : accent.withValues(alpha: 0.16),
              ),
              child: const SizedBox(height: 4),
            ),
          ),
        ],
        const SizedBox(width: 8),
        Text(strength, style: detail),
      ],
    );
  }
}
