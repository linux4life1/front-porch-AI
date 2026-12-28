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
import 'package:front_porch_ai/services/chat/relationship_tiers.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/realism_progress_row.dart';

class WaifuTeamDynamics extends StatelessWidget {
  const WaifuTeamDynamics({super.key, required this.session, required this.changed});
  final WaifuSession session;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) {
    final from = session.activeMember;
    final group = session.feelings;
    final locked = session.running || session.queued.isNotEmpty;
    final accent = AppColors.frostAccentOf(context);
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 6),
      childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      title: const Text('Team dynamics', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          group.feelings.isEmpty
              ? 'Requires two to four full characters. Lite characters sit out.'
              : '${session.coworker.name}’s perspective in this project. ${session.interaction == WaifuInteraction.focus ? "Focus silences banter." : "Applies on handoffs."}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final f in group.feelings)
          Builder(
            builder: (context) {
              final to = int.parse(f.memberId);
              final rival = session.dynamics.competes(from, to);
              final rank = session.dynamics.rivalry(from, to);
              final history = session.dynamics.memories(from, to);
              void update(int bond, bool compete) {
                if (session.running || session.queued.isNotEmpty || session.activeMember != from) return;
                session.dynamics.set(from, to, bond: bond, rival: compete);
                changed();
              }

              return Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context).withValues(alpha: .42),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: .26)),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Toward ${f.name}', style: Theme.of(context).textTheme.labelLarge),
                      PopupMenuButton<int>(
                        enabled: !locked,
                        tooltip: 'Change friendship with ${f.name}',
                        initialValue: f.score,
                        onSelected: (score) => update(score, rival),
                        itemBuilder: (_) => [
                          for (final score in [0, 60, 120])
                            PopupMenuItem(value: score, child: Text(RelationshipTiers.bondTierLabel(RelationshipTiers.bondTierFor(score)))),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: RealismProgressRow(
                                  label: 'Friendship',
                                  tier: f.tier,
                                  tierName: f.tierName,
                                  value: f.score,
                                  compact: true,
                                  progress: f.score / 120,
                                  color: accent,
                                  icon: Icons.favorite_rounded,
                                  tooltip: 'Choose how close ${session.coworker.name} feels to ${f.name}.',
                                ),
                              ),
                              const Icon(Icons.expand_more, size: 18),
                            ],
                          ),
                        ),
                      ),
                      Text('Respect · ${session.dynamics.respect(from, to)} / 12', style: Theme.of(context).textTheme.bodySmall),
                      SwitchListTile.adaptive(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Playful rivalry', style: TextStyle(fontSize: 12)),
                        value: rival,
                        onChanged: locked ? null : (value) => update(f.score, value),
                      ),
                      if (rank > 0) Text(['', 'First challenge', 'Growing rivalry', 'Friendly rivals'][rank], style: Theme.of(context).textTheme.bodySmall),
                      if (history.isNotEmpty)
                        ExpansionTile(
                          title: Text('Shared memories · ${history.length}', style: Theme.of(context).textTheme.bodySmall),
                          tilePadding: EdgeInsets.zero,
                          children: [
                            for (final memory in history)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(memory.text),
                                subtitle: Text(memory.joke ? 'Running joke' : 'Completed review'),
                                trailing: IconButton(
                                  tooltip: 'Forget memory',
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: locked
                                      ? null
                                      : () {
                                          session.dynamics.forget(memory);
                                          changed();
                                        },
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
