// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_identity_sections.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

bool stoopForcesAdult(CharacterCard? card, List<GroupMember>? members) {
  final fp = card?.frontPorchExtensions;
  if (fp != null && _hasPhrases(fp.intimateInto, fp.intimateNotInto)) {
    return true;
  }
  for (final m in members ?? const <GroupMember>[]) {
    if (_intimateIn(m.frontPorchExtensions?['realism_engine'])) return true;
  }
  return false;
}

bool stoopGroupCardForcesAdult(GroupCard card) {
  for (final m in card.members) {
    if (stoopForcesAdult(m, null)) return true;
  }
  for (final raw in card.rawMemberData) {
    final ext = raw['extensions'];
    final porch = ext is Map ? ext['front_porch'] : null;
    if (_intimateIn(porch is Map ? porch['realism_engine'] : null)) return true;
  }
  return false;
}

bool _hasPhrases(Object? into, Object? notInto) => stoopPhrases(into).isNotEmpty || stoopPhrases(notInto).isNotEmpty;

bool _intimateIn(Object? realism) {
  final prefs = realism is Map ? realism['intimate_preferences'] : null;
  return prefs is Map && _hasPhrases(prefs['into'], prefs['not_into']);
}

class StoopAdultFlag {
  bool value = false;

  bool _byRule = false;

  void reconcile({required bool forced}) {
    if (forced) {
      if (!value) {
        value = true;
        _byRule = true;
      }
    } else if (_byRule) {
      value = false;
      _byRule = false;
    }
  }

  void setByAuthor(bool v) {
    value = v;
    _byRule = false;
  }
}

class StoopAdultLockBanner extends StatelessWidget {
  const StoopAdultLockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: stoopAmberSoft(context),
          border: Border.all(color: AppColors.formAccentOf(context).withValues(alpha: 0.55)),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: AppColors.formAccentOf(context)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 16, color: stoopAmberText(context)),
                          const SizedBox(width: 8),
                          Text(
                            'This one has to go up as 18+',
                            style: TextStyle(color: stoopCream(context), fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'It carries intimate preferences, so I tag the whole '
                        'card 18+ no matter how tame the rest of the writing '
                        'is — and in a group, one member with them is enough.',
                        style: TextStyle(color: stoopCream2(context), fontSize: 12.5, height: 1.4),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Want it on The Stoop without the 18+ tag? Open it in '
                        'the character editor, clear the “Intimate '
                        'preferences” chips, save, then come back and share.',
                        style: TextStyle(color: stoopMute(context), fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StoopAdultSwitch extends StatelessWidget {
  final bool value;
  final bool locked;

  final bool pending;
  final ValueChanged<bool> onChanged;

  const StoopAdultSwitch({Key? key, required this.value, required this.locked, this.pending = false, required this.onChanged})
    : super(key: key ?? const Key('stoop-adult-switch'));

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: stoopCardGradient(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: stoopBorder(context)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          key: const Key('stoop-adult-switch-tile'),
          value: value,
          onChanged: (locked || pending) ? null : onChanged,
          activeThumbColor: Theme.of(context).colorScheme.error,
          title: Text('This content is NSFW (18+)', style: TextStyle(color: stoopCream(context))),
          subtitle: Text(
            pending
                ? 'Checking who’s in this group — one member with intimate '
                      'preferences makes the whole card 18+.'
                : locked
                ? 'Locked on — this one carries intimate preferences, so I '
                      'can’t let it go up as all-ages.'
                : 'Mark adult content so it’s hidden from people who haven’t '
                      'opted in.',
            style: TextStyle(color: stoopMute(context), fontSize: 12),
          ),
        ),
      ),
    );
  }
}
