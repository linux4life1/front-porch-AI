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
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

class MemberSettings extends StatelessWidget {
  const MemberSettings({super.key, required this.session, required this.select});
  final WaifuSession session;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) =>
      IconButton(tooltip: 'Member settings', icon: const Icon(Icons.manage_accounts_outlined), onPressed: session.teamLocked ? null : () => _open(context));

  Future<void> _open(BuildContext context) async {
    final slot = session.activeMember;
    final name = session.member(slot).name;
    final managed = context.read<LLMProvider?>()?.isLocal == true;
    final manager = context.read<ModelManager?>();
    if (managed) await manager?.refreshModels();
    if (!context.mounted || session.teamLocked || slot != session.activeMember) return;
    final paths = <String>{if (managed && manager != null) ...manager.models.map((file) => file.path)};
    var role = session.role(slot);
    var path = session.model(slot) ?? '';
    final peers = session.roster.where((i) => i != slot);
    var successor = peers.firstOrNull;
    var removing = false;
    final count = session.tasks.where((t) => t.owner == slot).length;
    var submitted = false;
    final ok = await showWarmDialogOf<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => WarmDialog(
          title: removing ? 'Remove $name from this team?' : '$name · Member settings',
          icon: removing ? Icons.person_remove_outlined : Icons.manage_accounts_outlined,
          destructive: removing,
          width: 420,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (removing) ...[
                  Text(
                    'Transfer all $count assigned cards, including completed work. Past messages and reviews keep their original authors. The library card stays available.',
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<int>(
                    initialValue: successor,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Transfer cards and select'),
                    items: [
                      for (final i in peers)
                        DropdownMenuItem(
                          value: i,
                          child: Text(session.member(i).name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (i) => update(() => successor = i),
                  ),
                ] else ...[
                  DropdownButtonFormField<StudioRole>(
                    initialValue: role,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Team role'),
                    items: [for (final r in StudioRole.values) DropdownMenuItem(value: r, child: Text(r.label))],
                    onChanged: (r) => update(() => role = r!),
                  ),
                  const SizedBox(height: 8),
                  Text(role == StudioRole.general ? 'Follow the task and character card.' : role.guidance),
                  const SizedBox(height: 22),
                  DropdownButtonFormField<String>(
                    initialValue: path,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Coding model'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Shared model')),
                      for (final file in paths)
                        DropdownMenuItem(
                          value: file,
                          child: Tooltip(
                            message: file,
                            child: Text(p.basename(file), overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      if (path.isNotEmpty && !paths.contains(path))
                        DropdownMenuItem(
                          value: path,
                          enabled: false,
                          child: Text('Unavailable · ${p.basename(path)}', overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: paths.isEmpty && path.isEmpty ? null : (v) => update(() => path = v!),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    !managed
                        ? 'Use managed KoboldCpp to choose a local model for this teammate.'
                        : paths.isEmpty
                        ? 'Add a local model in Model Manager first.'
                        : 'KoboldCpp loads this model when you send work and restores the shared model afterward. Large models can take a while. Banter and lessons use the shared model.',
                  ),
                  if (successor != null) ...[
                    const Divider(height: 32),
                    TextButton.icon(
                      icon: const Icon(Icons.person_remove_outlined),
                      label: const Text('Remove from team…'),
                      onPressed: () => update(() => removing = true),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (submitted) return;
                submitted = true;
                Navigator.pop(ctx, true);
              },
              child: Text(removing ? 'Transfer and remove' : 'Apply'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted || session.teamLocked || slot != session.activeMember) return;
    if (removing) {
      if (!session.removeMember(slot, successor!)) return;
    } else {
      session.configure(slot, role, path);
    }
    select(session.activeMember);
  }
}
