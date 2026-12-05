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

import 'package:front_porch_ai/services/avatar_gallery.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_controller.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_section_header.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_tile.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class AvatarGalleryLooksSection extends StatelessWidget {
  const AvatarGalleryLooksSection({
    super.key,
    required this.controller,
    required this.onAddLook,
    required this.onReplacePortrait,
    required this.onDelete,
    required this.onDeletePortrait,
  });

  final AvatarGalleryController controller;
  final VoidCallback onAddLook;
  final VoidCallback onReplacePortrait;

  final ValueChanged<String> onDelete;

  final VoidCallback onDeletePortrait;

  bool get _inChat => controller.mode == WardrobeMode.inChat;

  @override
  Widget build(BuildContext context) {
    final portrait = controller.portraitFile();
    final selected = controller.selectedFaceId;
    final tiles = <Widget>[];

    if (portrait != null) {
      tiles.add(
        AvatarTile(
          key: ValueKey('portrait-${controller.mediaGen}'),
          imageFile: portrait,
          imageVersion: controller.mediaGen,
          caption: 'Portrait',
          starred: controller.favoriteId == null,
          onStar: () => controller.setFavorite(null),
          actionLabel: 'Replace portrait',
          onAction: onReplacePortrait,
          onDelete: controller.looks.isEmpty ? null : onDeletePortrait,
          deleteTooltip: 'Swap portrait',
          onTap: _inChat ? () => controller.selectFaceInChat(kPortraitFaceId) : null,
          badge: _inChat && (selected == null || selected == kPortraitFaceId) ? 'Showing' : null,
          highlighted: _inChat && (selected == null || selected == kPortraitFaceId),
          badgeColor: AppColors.formAccentOf(context),
        ),
      );
    } else {
      tiles.add(GalleryAddTile(label: 'Set portrait', onTap: onReplacePortrait));
    }

    for (final look in controller.looks) {
      tiles.add(
        AvatarTile(
          key: ValueKey('look-${look.id}'),
          imageFile: controller.fileFor(look),
          imageVersion: controller.mediaGen,
          starred: controller.favoriteId == look.id,
          onStar: () => controller.setFavorite(look.id),
          onDelete: () => onDelete(look.id),
          onTap: _inChat ? () => controller.selectFaceInChat(look.id) : null,
          badge: _inChat && selected == look.id ? 'Showing' : null,
          highlighted: _inChat && selected == look.id,
          badgeColor: AppColors.formAccentOf(context),
        ),
      );
    }

    tiles.add(GalleryAddTile(label: 'Add avatar', onTap: onAddLook));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AvatarGallerySectionHeader(
          title: 'Gallery avatars',
          subtitle: _inChat
              ? 'Tap one to show it in this chat · ★ sets the default face'
              : portrait == null
              ? 'Set a portrait, or Add avatar · ★ is the card cover'
              : 'Outfits, scenes, moods · ★ sets the default + card cover',
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.8,
          children: tiles,
        ),
      ],
    );
  }
}
