// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class KoboldStatusBar extends StatelessWidget {
  const KoboldStatusBar({super.key, required this.status, required this.phase});

  final String status;
  final KoboldPhase phase;

  @override
  Widget build(BuildContext context) {
    final loading =
        phase == KoboldPhase.starting || phase == KoboldPhase.loading;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerOf(context),
        border: Border(top: BorderSide(color: AppColors.borderOf(context))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status,
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
          if (loading) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: AppColors.surfaceContainerOf(context),
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.porchHoneyOf(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class KoboldHomeStatus extends StatelessWidget {
  const KoboldHomeStatus({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    var status = '';
    var phase = KoboldPhase.stopped;
    try {
      final kobold = context.watch<KoboldService>();
      status = kobold.modelLoadingStatus;
      phase = kobold.phase;
    } on ProviderNotFoundException {
      return child;
    }
    var localChat = true;
    try {
      localChat = context.watch<LLMProvider>().isLocal;
    } on ProviderNotFoundException {
      /* no-op */
    }
    if (status.isEmpty || (phase == KoboldPhase.stopped && !localChat)) {
      return child;
    }
    return Column(
      children: [
        Expanded(child: child),
        KoboldStatusBar(status: status, phase: phase),
      ],
    );
  }
}
