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
//
// ChatPage input column: the trust-repair and guest-activity banners, the
// slash-command and @-mention helpers, the pending photo and the shared send
// path, and the no-mic dialog. The bar itself lives in
// chat_page.input_bar.dart.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/capability/capability.dart';

class PendingImageSlot {
  PendingImageSlot({required this.update});

  final void Function(VoidCallback fn) update;

  Uint8List? bytes;
  bool? visionOk;
  String? blindReason;

  void clear() => update(() {
    bytes = null;
    visionOk = null;
    blindReason = null;
  });

  Future<void> pick(BuildContext context) async {
    final picked = await pickChatImageAttachment(context);
    if (picked == null || !context.mounted) return;
    await accept(context, picked);
  }

  Future<void> accept(BuildContext context, Uint8List picked) async {
    final llmProvider = Provider.of<LLMProvider>(context, listen: false);
    final storage = Provider.of<StorageService>(context, listen: false);
    update(() {
      bytes = picked;
      visionOk = null;
      blindReason = null;
    });
    final isLocalBackend = llmProvider.activeBackend == BackendType.kobold;
    final support = await VisionSupportResolver.instance.resolveForActiveLlm(
      backend: llmProvider.activeBackend,
      storage: storage,
    );
    if (!context.mounted || bytes == null) return;
    update(() {
      visionOk = support.supported;
      blindReason = support.supported
          ? null
          : (support.source == VisionSource.unknown
                ? 'vision support couldn\'t be verified (the server didn\'t '
                      'answer the check), so the photo is described offline '
                      'instead'
                : (isLocalBackend
                      ? 'your local model has no vision projector (mmproj) '
                            'loaded, so it processes text only'
                      : 'the selected API model is text-only and doesn\'t '
                            'accept images'));
    });
  }
}

void sendComposerMessage(
  ChatService chatService, {
  required TextEditingController controller,
  required PendingImageSlot pendingImage,
}) {
  final pending = chatService.observerMode ? null : pendingImage.bytes;
  final text = controller.text;
  if ((text.trim().isEmpty && pending == null) || chatService.sendBusyReason != null) {
    return;
  }
  final testing = chatService.sendRefusal(text, withImage: pending != null);
  if (testing != null) {
    chatService.announceLookupForce(testing);
    return;
  }
  final lookupBlock = chatService.lookupCommandBlock(text);
  if (lookupBlock != null) {
    chatService.announceLookupForce(lookupBlock);
    return;
  }
  chatService.sendMessage(text, imageBytes: pending);
  if (pending != null) {
    pendingImage.clear();
  }
  controller.clear();
}

class ChatInputArea extends StatelessWidget {
  const ChatInputArea({
    super.key,
    required this.chatService,
    required this.controller,
    required this.focusNode,
    required this.inputBar,
  });

  final ChatService chatService;
  final TextEditingController controller;
  final FocusNode focusNode;
  final Widget inputBar;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (chatService.pendingTrustRepair)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: StatusColors.warningPanelOf(context),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 14, color: StatusColors.warningOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trust is on the line — your next message is your only chance to explain yourself.',
                    style: TextStyle(color: StatusColors.warningOf(context), fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),

        StoppedReplyNotice(chatService: chatService),

        if (chatService.guestActivityStatus != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: chatService.guestActivityIsError
                ? StatusColors.warningPanelOf(context)
                : AppColors.surfaceContainerOf(context),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: chatService.isGuestBusy
                      ? CircularProgressIndicator(strokeWidth: 2, color: AppColors.relationshipAccentOf(context))
                      : Icon(
                          chatService.guestActivityIsError ? Icons.warning_amber_rounded : Icons.info_outline,
                          size: 14,
                          color: chatService.guestActivityIsError
                              ? StatusColors.warningOf(context)
                              : AppColors.relationshipAccentOf(context),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    chatService.guestActivityStatus!,
                    style: TextStyle(
                      color: chatService.guestActivityIsError
                          ? StatusColors.warningOf(context)
                          : AppColors.textSecondary(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

        if (chatService.isSendWaitingOnSettle)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: AppColors.surfaceContainerOf(context),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.porchAmberOf(context)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Got it — sending when the last reply is fully wrapped up.',
                    style: TextStyle(
                      color: AppColors.textSecondary(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final m = RegExp(r'^/(\w*)$').firstMatch(value.text);
            if (m == null) return const SizedBox.shrink();
            final prefix = m.group(1)!.toLowerCase();
            final matches = ChatCommandHandler.commands.where((c) => c.command.startsWith(prefix)).toList();
            if (matches.isEmpty) return const SizedBox.shrink();
            return _SlashCommandHelper(matches: matches, controller: controller, focusNode: focusNode);
          },
        ),

        MentionAutocomplete(controller: controller, focusNode: focusNode),

        inputBar,
      ],
    );
  }
}

class _SlashCommandHelper extends StatelessWidget {
  const _SlashCommandHelper({required this.matches, required this.controller, required this.focusNode});

  final List<SlashCommandInfo> matches;
  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: matches.length,
        separatorBuilder: (_, _) =>
            Divider(height: 1, thickness: 1, color: AppColors.borderOf(context).withValues(alpha: 0.4)),
        itemBuilder: (context, i) {
          final c = matches[i];
          return InkWell(
            onTap: () {
              final text = '/${c.command} ';
              controller.value = TextEditingValue(
                text: text,
                selection: TextSelection.collapsed(offset: text.length),
              );
              focusNode.requestFocus();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 200,
                    child: Text(
                      c.example,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'monospace',
                        color: AppColors.relationshipAccent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      c.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary(context)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

void showNoMicDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.cardOf(context),
      icon: Icon(Icons.mic_off, color: StatusColors.dangerOf(context), size: 40),
      title: Text('No Microphone Detected', style: TextStyle(color: AppColors.textPrimary(context))),
      content: Text(
        'No microphone was found or microphone permission was denied.\n\n'
        '• Check that a microphone is connected\n'
        '• Grant microphone permission if prompted\n'
        '• Select a specific microphone in Settings → Voice Input',
        style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );
}
