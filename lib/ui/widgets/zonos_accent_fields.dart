// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../models/zonos_accent.dart';

class ZonosAccentFields extends StatelessWidget {
  const ZonosAccentFields({super.key, required this.value, required this.onChanged});

  final ZonosAccent? value;
  final ValueChanged<ZonosAccent?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(current?.kind),
          initialValue: current?.kind.name ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'ZONOS3 accent'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Off · use the voice’s own accent')),
            for (final accent in ZonosAccentKind.values) DropdownMenuItem(value: accent.name, child: Text(accent.label)),
          ],
          onChanged: (id) {
            if (id == null || id.isEmpty) {
              onChanged(null);
            } else {
              onChanged((kind: ZonosAccentKind.values.byName(id), strength: current?.strength ?? 2.0));
            }
          },
        ),
        if (current != null) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<double>(
            key: ValueKey(current.strength),
            initialValue: current.strength,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Accent strength'),
            items: [for (final strength in zonosAccentStrengths) DropdownMenuItem(value: strength, child: Text('${strength.toStringAsFixed(1)}×'))],
            onChanged: (strength) {
              if (strength != null) onChanged((kind: current.kind, strength: strength));
            },
          ),
          const SizedBox(height: 6),
          const Text('Higher strengths can change the voice quality. Start at 2.0×.'),
        ],
      ],
    );
  }
}
