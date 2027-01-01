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

import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';

class StoopWizardSteps extends StatelessWidget {
  final List<String> steps;

  final int current;

  const StoopWizardSteps({super.key, required this.steps, required this.current});

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      children.add(_dot(context, i, steps[i]));
      if (i < steps.length - 1) children.add(_line(context));
    }
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: children);
  }

  Widget _dot(BuildContext context, int step, String label) {
    final isActive = current >= step;
    final isCurrent = current == step;
    final control = stoopControl(context, active: isActive);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: control.color,
            gradient: control.gradient,
            border: isCurrent
                ? Border.all(color: stoopCream(context), width: 2)
                : isActive
                ? null
                : Border.all(color: stoopBorderHi(context)),
          ),
          child: Center(
            child: isActive && !isCurrent
                ? Icon(Icons.check, size: 14, color: stoopActionInk(context))
                : Text(
                    '${step + 1}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isActive ? stoopActionInk(context) : stoopMute(context)),
                  ),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 10, color: isCurrent ? stoopAmberText(context) : stoopFaint(context))),
      ],
    );
  }

  Widget _line(BuildContext context) => Container(width: 24, height: 2, margin: const EdgeInsets.only(bottom: 14), color: stoopBorder(context));
}
