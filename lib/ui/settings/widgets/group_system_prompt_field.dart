// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/services/prompt_slots.dart';

import 'prompt_slot_card.dart';

class GroupSystemPromptField extends StatelessWidget {
  const GroupSystemPromptField({super.key});

  @override
  Widget build(BuildContext context) => const PromptSlotCard(
    slot: PromptSlot.group,
    title: 'Group system prompt',
    fieldLabel: 'Group system prompt',
    helper:
        'Used in every group chat, unless that group has its own prompt '
        'in Edit group. Front Porch adds its own turn rules, and '
        "Director Mode's, on top either way.",
  );
}
