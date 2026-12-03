// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/widgets/realism_form_section/realism_form_section.dart';

Widget memberStartsAwayRow(BuildContext context, bool value, ValueChanged<bool> onChanged, {String? memberName}) =>
    buildRealismToggleRow(
      icon: Icons.pause_circle_outline,
      label: 'Starts away',
      subtitle:
          'Every chat you make with this group starts '
          "${memberName ?? 'them'} Away, before any turn runs. "
          'Only Back at the door brings them in.',
      value: value,
      onChanged: onChanged,
      context: context,
    );
