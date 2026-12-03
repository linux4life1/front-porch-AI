// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'chat_places_panel.picker.dart';

class ChatPlaceEmptySettingCard extends StatelessWidget {
  const ChatPlaceEmptySettingCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderOf(context).withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No setting yet',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
          ),
          const SizedBox(height: 4),
          Text(
            'Pick a place to own weather, seasons, and the room description for this chat.',
            style: TextStyle(fontSize: 10.5, height: 1.3, color: AppColors.textTertiary(context)),
          ),
        ],
      ),
    );
  }
}

class ChatPlaceSettingCard extends StatelessWidget {
  final ChatService chat;
  final World world;
  final List<String> loreIds;
  final WorldRepository? worlds;

  const ChatPlaceSettingCard({super.key, required this.chat, required this.world, required this.loreIds, this.worlds});

  @override
  Widget build(BuildContext context) {
    final repo = worlds;
    List<String> liveLore() => chat.chatLoreWorldIds;
    String? livePrimary() => chat.chatPrimaryWorldId;
    final parentId = world.parentWorldId;
    final parentWorld = (repo == null || parentId == null || parentId.isEmpty) ? null : repo.worldById(parentId);
    final reach = repo == null ? const <World>[] : reachablePlaces(world, repo.placeWorlds, repo.worldById);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: AppColors.formAccentOf(context).withValues(alpha: 0.10),
        border: Border.all(color: AppColors.formAccentOf(context).withValues(alpha: 0.40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ChatPlaceRolePill(label: 'SETTING', accent: true),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  world.name,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Move to lore',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.arrow_downward, size: 16, color: AppColors.textTertiary(context)),
                onPressed: chat.isGenerating
                    ? null
                    : () async {
                        final ok = await confirmChatPlaceChange(
                          context,
                          title: 'Move to lore?',
                          body: 'Move to lore? Weather will turn off for this chat.',
                        );
                        if (!ok) return;
                        await chat.setChatPlaceSlots(
                          primaryId: null,
                          loreIds: [
                            world.id,
                            for (final l in liveLore())
                              if (l != world.id) l,
                          ],
                        );
                      },
              ),
              IconButton(
                tooltip: 'Remove setting',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 16, color: AppColors.textTertiary(context)),
                onPressed: chat.isGenerating
                    ? null
                    : () async {
                        await chat.setChatPlaceSlots(primaryId: null, loreIds: liveLore());
                      },
              ),
            ],
          ),
          if (parentWorld != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 8, 0),
              child: Text(
                'inside ${parentWorld.name}',
                style: TextStyle(fontSize: 10.5, color: AppColors.textTertiary(context)),
              ),
            ),
          if (repo != null && reach.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 0),
              child: DropdownButtonFormField<String>(
                key: const Key('place-move-scene'),
                // ignore: deprecated_member_use
                value: world.id,
                isExpanded: true,
                menuMaxHeight: 320,
                dropdownColor: AppColors.surfaceContainerOf(context),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Move the scene',
                  labelStyle: TextStyle(fontSize: 10.5, color: AppColors.textTertiary(context)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.borderOf(context).withValues(alpha: 0.5)),
                  ),
                ),
                style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary(context)),
                items: [
                  for (final r in reach)
                    DropdownMenuItem(
                      value: r.id,
                      child: Text(r.id == world.id ? '${r.name} (here)' : r.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: chat.isGenerating
                    ? null
                    : (id) async {
                        if (id == null) return;
                        final old = livePrimary() ?? world.id;
                        if (id == old) return;
                        final target = repo.worldById(id);
                        if (target == null) return;
                        await chat.setChatPlaceSlots(
                          primaryId: target.id,
                          loreIds: [
                            old,
                            for (final l in liveLore())
                              if (l != target.id && l != old) l,
                          ],
                        );
                      },
              ),
            ),
          if (repo != null && reach.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: Text(
                'The old place stays as a lore place for the rest of the scene.',
                style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context), height: 1.3),
              ),
            ),
        ],
      ),
    );
  }
}

class ChatPlaceLoreTile extends StatelessWidget {
  final int index;
  final World world;
  final ChatService chat;
  final String? primaryId;
  final List<String> loreIds;
  final String? insideName;

  const ChatPlaceLoreTile({
    super.key,
    required this.index,
    required this.world,
    required this.chat,
    required this.primaryId,
    required this.loreIds,
    this.insideName,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.borderOf(context).withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: Icon(Icons.drag_handle, size: 16, color: AppColors.textTertiary(context)),
            ),
            const SizedBox(width: 6),
            const ChatPlaceRolePill(label: 'LORE', accent: false),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    world.name,
                    style: TextStyle(fontSize: 12, color: AppColors.textPrimary(context)),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (insideName != null)
                    Text(
                      'inside $insideName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context)),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Use as setting',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.arrow_upward, size: 16, color: AppColors.textTertiary(context)),
              onPressed: chat.isGenerating
                  ? null
                  : () async {
                      final livePrimary = chat.chatPrimaryWorldId;
                      final nextLore = [
                        ?livePrimary,
                        for (final id in chat.chatLoreWorldIds)
                          if (id != world.id) id,
                      ];
                      if (livePrimary != null) {
                        final ok = await confirmChatPlaceChange(
                          context,
                          title: 'Replace setting?',
                          body: 'Replace setting? Weather and room description will switch to ${world.name}.',
                        );
                        if (!ok) return;
                      }
                      await chat.setChatPlaceSlots(primaryId: world.id, loreIds: nextLore);
                    },
            ),
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 16, color: AppColors.textTertiary(context)),
              onPressed: chat.isGenerating
                  ? null
                  : () async {
                      await chat.setChatPlaceSlots(
                        primaryId: chat.chatPrimaryWorldId,
                        loreIds: [
                          for (final id in chat.chatLoreWorldIds)
                            if (id != world.id) id,
                        ],
                      );
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class ChatPlaceRolePill extends StatelessWidget {
  final String label;
  final bool accent;

  const ChatPlaceRolePill({super.key, required this.label, required this.accent});

  @override
  Widget build(BuildContext context) {
    final color = accent ? AppColors.formAccentOf(context) : AppColors.textTertiary(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: accent ? color.withValues(alpha: 0.18) : Colors.transparent,
        border: Border.all(color: color.withValues(alpha: accent ? 0.55 : 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: color),
      ),
    );
  }
}
