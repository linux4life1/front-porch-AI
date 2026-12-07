// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/card_mode.dart';

const scenarioSettingHelp = 'Leave blank to choose the setting in chat.';
const scenarioOpeningHelp = 'With no greetings, the player speaks first.';
const scenarioRulesHelp =
    'Chat uses the first 2,000 characters. The card keeps the full text.';
const scenarioNewChatHelp =
    'New chats use changes to card type, setting, scene notes, narration style, '
    'facilitation rules and reply examples. Advanced prompts can affect existing chats.';
const scenarioGroupScopeHelp = 'These edits apply only to this group member.';

class ScenarioCardTypeField extends StatefulWidget {
  const ScenarioCardTypeField({
    super.key,
    required this.scenario,
    required ValueChanged<bool> onChanged,
    this.unsupported = false,
  }) : onScenarioChanged = onChanged,
       mode = null,
       onModeChanged = null;

  const ScenarioCardTypeField.all({
    super.key,
    required CardMode this.mode,
    required ValueChanged<CardMode> this.onModeChanged,
  }) : scenario = false,
       unsupported = false,
       onScenarioChanged = null;

  final bool scenario;
  final bool unsupported;
  final ValueChanged<bool>? onScenarioChanged;
  final CardMode? mode;
  final ValueChanged<CardMode>? onModeChanged;

  CardMode get value =>
      mode ??
      (unsupported
          ? CardMode.unsupported
          : scenario
          ? CardMode.scenario
          : CardMode.character);

  void select(bool? value) {
    if (onModeChanged != null) {
      onModeChanged!(
        value == null
            ? CardMode.bot
            : value
            ? CardMode.scenario
            : CardMode.character,
      );
    } else if (value != null) {
      onScenarioChanged!(value);
    }
  }

  @override
  State<ScenarioCardTypeField> createState() => _ScenarioCardTypeFieldState();
}

class _ScenarioCardTypeFieldState extends State<ScenarioCardTypeField> {
  final _focus = FocusNode(debugLabel: 'Card type');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ExcludeSemantics(child: Text('Card type')),
      Semantics(
        label: 'Card type',
        child: DropdownButton<bool>(
          isExpanded: true,
          focusNode: _focus,
          // Null is the Bot menu value. Unsupported is disabled.
          value: switch (widget.value) {
            CardMode.character => false,
            CardMode.scenario => true,
            _ => null,
          },
          hint: Text(widget.value.label),
          disabledHint: const Text('Unsupported card type'),
          onChanged: widget.value == CardMode.unsupported
              ? null
              : widget.select,
          items: [
            const DropdownMenuItem(value: false, child: Text('Character')),
            const DropdownMenuItem(value: true, child: Text('Scenario')),
            if (widget.mode != null && widget.value != CardMode.unsupported)
              const DropdownMenuItem(value: null, child: Text('Bot')),
          ],
        ),
      ),
      Text(switch (widget.value) {
        CardMode.unsupported =>
          'This card’s type is preserved. This version opens it as Character.',
        CardMode.scenario =>
          'Runs a scene without a primary character and leaves your choices to you.',
        CardMode.bot => 'Speaks directly to you in its own voice.',
        CardMode.character => 'Plays a character in the story.',
      }),
    ],
  );
}
