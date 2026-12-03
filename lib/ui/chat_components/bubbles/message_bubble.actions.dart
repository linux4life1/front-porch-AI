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
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../widgets/composer_draft_scope.dart';
import '../widgets/regen_critique_field.dart';
import 'theme_border_resolver.dart';

typedef OpenVariantPicker =
    Future<void> Function({required String title, required Future<void> Function(int) onSelect});

class GreetingSwipeRow extends StatelessWidget {
  const GreetingSwipeRow({super.key, required this.index, required this.openVariantPicker});

  final int index;
  final OpenVariantPicker openVariantPicker;

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatService>(
      builder: (context, chatService, _) {
        if (!chatService.isSelectableGreeting(index)) {
          return const SizedBox.shrink();
        }
        final allGreetings = chatService.openingAllGreetings;

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                onTap: () => chatService.cycleGreeting(-1),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.chevron_left, size: 20, color: AppColors.textSecondary(context)),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '${chatService.greetingIndex + 1}/${allGreetings.length}',
                style: TextStyle(color: ChatColors.regenOf(context), fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => chatService.cycleGreeting(1),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.chevron_right, size: 20, color: AppColors.textSecondary(context)),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'Select greet',
                child: InkWell(
                  onTap: () => openVariantPicker(title: 'Select greet', onSelect: chatService.selectGreeting),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.view_list, size: 18, color: AppColors.porchAmberOf(context)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class MessageActionRow extends StatelessWidget {
  const MessageActionRow({super.key, required this.message, required this.index, required this.openVariantPicker});

  final ChatMessage message;
  final int index;
  final OpenVariantPicker openVariantPicker;

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatService>(
      builder: (context, chatService, _) {
        final isLastBotMessage = index == chatService.messages.length - 1 && !chatService.isGenerating;
        final hasSwipes = message.swipes.length > 1;
        final isRegenHostBelowGuests =
            index == chatService.regenerableHostBelowGuestsIndex && !chatService.isGenerating;

        if (!isLastBotMessage && !hasSwipes && !isRegenHostBelowGuests) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isRegenHostBelowGuests) ...[
                Tooltip(
                  message: 'Regenerate main character (removes the NPC’s reply)',
                  child: InkWell(
                    onTap: () => promptLookupRegen(context, chatService, chatService.regenerateMainCharacter),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.refresh, size: 20, color: ChatColors.regenOf(context)),
                    ),
                  ),
                ),
                if (hasSwipes) const SizedBox(width: 12),
              ],
              if (isLastBotMessage && index != 0) ...[
                Tooltip(
                  message: 'Regenerate',
                  child: InkWell(
                    onTap: () => promptLookupRegen(context, chatService, chatService.regenerateLastMessage),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.refresh, size: 20, color: ChatColors.regenOf(context)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (isLastBotMessage) ...[
                Tooltip(
                  message: 'Continue generation',
                  child: InkWell(
                    onTap: () => chatService.continueGeneration(),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.arrow_downward, size: 20, color: ChatColors.continueOf(context)),
                    ),
                  ),
                ),
                if (hasSwipes) const SizedBox(width: 12),
              ],
              if (hasSwipes) ...[
                InkWell(
                  onTap: () => chatService.swipeMessage(index, -1),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_left, size: 20, color: AppColors.textSecondary(context)),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '${message.swipeIndex + 1}/${message.swipes.length}',
                  style: TextStyle(color: ChatColors.swipeOf(context), fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => chatService.swipeMessage(index, 1),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_right, size: 20, color: AppColors.textSecondary(context)),
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Select variant',
                  child: InkWell(
                    onTap: () =>
                        openVariantPicker(title: 'Select variant', onSelect: (i) => chatService.selectSwipe(index, i)),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.view_list, size: 18, color: AppColors.porchAmberOf(context)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class SuggestActionsColumn extends StatelessWidget {
  const SuggestActionsColumn({super.key, required this.index, required this.theme});

  final int index;
  final ResolvedThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatService>(
      builder: (context, chatService, _) {
        final isLast = index == chatService.messages.length - 1 && !chatService.isGenerating;
        if (!isLast) return const SizedBox.shrink();

        final actions = chatService.suggestedActions;
        final isGenerating = chatService.isGeneratingActions;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: InkWell(
                onTap: isGenerating ? null : () => chatService.generateActions(),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isGenerating)
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.textTertiary(context)),
                        )
                      else
                        Icon(Icons.lightbulb_outline, size: 13, color: theme.accent ?? AppColors.textTertiary(context)),
                      const SizedBox(width: 5),
                      Text(
                        isGenerating ? 'Thinking...' : 'Suggest actions',
                        style: TextStyle(fontSize: 11, color: theme.accent ?? AppColors.textTertiary(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: actions.map((action) {
                    final composer = ComposerDraftScope.maybeOf(context);
                    final pill = InkWell(
                      onTap: composer == null ? () => chatService.sendMessage(action) : () => composer.put(action),
                      onLongPress: composer == null ? null : () => composer.send(action),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.hairlineOf(context, 0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: InkColors.lineOf(context)),
                        ),
                        child: Text(
                          action,
                          style: TextStyle(fontSize: 12, color: theme.accent ?? AppColors.textSecondary(context)),
                        ),
                      ),
                    );
                    if (composer == null) return pill;
                    return Tooltip(
                      message:
                          'Click to put it in your message box. '
                          'Hold to send it now.',
                      triggerMode: TooltipTriggerMode.manual,
                      child: pill,
                    );
                  }).toList(),
                ),
              ),
          ],
        );
      },
    );
  }
}
