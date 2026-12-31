// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Match the Material theme used by the app shell and its inherited widgets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/settings/widgets/widgets.dart';

class InnerLifeSettings extends StatelessWidget {
  const InnerLifeSettings({
    super.key,
    required this.enabled,
    required this.reveal,
    required this.signal,
    required this.onEnable,
    required this.onReveal,
  });
  final bool enabled, reveal;
  final ExpandSignal? signal;
  final ValueChanged<bool> onEnable, onReveal;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      FeatureRow(
        icon: Icons.layers_outlined,
        label: 'Inner Life',
        subtitle: 'Carry a second feeling beneath the main mood.',
        blurb: 'With Realism on, a strong feeling can linger as the mood changes. The reply model may receive a subtle cue. No extra AI request is needed.',
        expandDetailsSignal: signal,
        value: enabled,
        onChanged: onEnable,
      ),
      FeatureRow(
        icon: Icons.visibility_outlined,
        label: 'Show inner feelings',
        subtitle: 'Reveal unspoken feelings in Character State.',
        blurb: 'This only changes what you see. Private means the character tends to keep it unspoken. Feelings are saved with the chat.',
        expandDetailsSignal: signal,
        need: FeatureNeed.needs,
        dependsOn: 'Inner Life',
        satisfied: enabled,
        value: reveal,
        onChanged: onReveal,
      ),
    ],
  );
}
