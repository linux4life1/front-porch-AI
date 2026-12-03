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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/home/cards/home_card_menu.dart';
import 'package:front_porch_ai/ui/pages/home/cards/library_drag_payload.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

class FolderGridCard extends StatelessWidget {
  const FolderGridCard({
    super.key,
    required this.folder,
    required this.onAcceptFolderDrop,
    required this.onFolderTap,
    required this.onFolderDialogAction,
    required this.onResolveCharImage,
    this.acceptsDrops = true,
  });

  final CharacterFolder folder;

  final void Function(Object item, CharacterFolder folder) onAcceptFolderDrop;
  final void Function(CharacterFolder folder) onFolderTap;
  final void Function(FolderDialogAction action, {CharacterFolder? folder, String? parentId}) onFolderDialogAction;
  final File Function(CharacterCard card) onResolveCharImage;

  final bool acceptsDrops;

  List<File> _folderPreviewImages(BuildContext context, CharacterFolder folder, int max) {
    if (folder.characterPaths.isEmpty) return const [];
    final repo = Provider.of<CharacterRepository>(context, listen: false);
    final byFilename = <String, CharacterCard>{};
    for (final c in repo.characters) {
      final p = c.imagePath;
      if (p != null) byFilename.putIfAbsent(path.basename(p), () => c);
    }
    final files = <File>[];
    for (final ref in folder.characterPaths) {
      final card = byFilename[path.basename(ref)];
      if (card != null) {
        files.add(onResolveCharImage(card));
        if (files.length >= max) break;
      }
    }
    return files;
  }

  @override
  Widget build(BuildContext context) {
    final charCount = folder.characterPaths.length;
    final groupCount = folder.groupIds.length;

    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) => acceptsDrops && libraryDragCount(details.data) > 0,
      onAcceptWithDetails: (details) {
        onAcceptFolderDrop(details.data, folder);
      },
      builder: (context, candidateData, rejectedData) {
        final isHovering = acceptsDrops && candidateData.isNotEmpty;
        final dropping = isHovering ? libraryDragCount(candidateData.first) : 0;
        return Card(
          color: isHovering ? AppColors.porchAmberOf(context).withValues(alpha: 0.15) : AppColors.cardOf(context),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: AppCorners.of(context).circular(16),
            side: BorderSide(
              color: isHovering ? AppColors.porchAmberOf(context) : AppColors.borderOf(context),
              width: isHovering ? 2 : 1,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: InkWell(
                  onTap: () => onFolderTap(folder),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isSmall = constraints.maxHeight < 200;
                      final isTiny = constraints.maxHeight < 140;
                      final iconSize = isTiny ? 32.0 : (isSmall ? 48.0 : 72.0);
                      final previewSide = (constraints.maxWidth * 0.78).clamp(64.0, 220.0);
                      final fontSize = isTiny ? 11.0 : (isSmall ? 13.0 : 16.0);

                      final previews = _folderPreviewImages(context, folder, 4);

                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (previews.isEmpty)
                            Icon(
                              Icons.folder,
                              size: iconSize,
                              color: isHovering ? AppColors.porchAmberOf(context) : AppColors.iconSecondary(context),
                            )
                          else
                            GroupAvatarMontage(images: previews, side: previewSide),
                          SizedBox(height: isTiny ? 4 : (isSmall ? 8 : 16)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              folder.name,
                              style: TextStyle(
                                color: AppColors.textPrimary(context),
                                fontWeight: FontWeight.bold,
                                fontSize: fontSize,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: isTiny ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!isTiny) ...[
                            SizedBox(height: isSmall ? 4 : 8),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: dropping > 0
                                  ? Text(
                                      'Drop to move $dropping here',
                                      style: TextStyle(
                                        color: AppColors.porchAmberOf(context),
                                        fontSize: isSmall ? 11 : 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  : Text(
                                      groupCount > 0
                                          ? '$charCount character${charCount == 1 ? '' : 's'}'
                                                ' · $groupCount group${groupCount == 1 ? '' : 's'}'
                                          : '$charCount character${charCount == 1 ? '' : 's'}',
                                      style: TextStyle(
                                        color: AppColors.textSecondary(context),
                                        fontSize: isSmall ? 11 : 13,
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: _FolderMenuButton(folder: folder, onFolderDialogAction: onFolderDialogAction),
              ),
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onSecondaryTapUp: (details) =>
                      _showFolderMenu(context, details.globalPosition, folder, onFolderDialogAction),
                  child: const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

void _showFolderMenu(
  BuildContext context,
  Offset position,
  CharacterFolder folder,
  void Function(FolderDialogAction action, {CharacterFolder? folder, String? parentId}) onFolderDialogAction,
) {
  showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
    color: AppColors.surfaceContainerOf(context),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    items: [
      homeCardMenuItem(context, value: 'rename', icon: Icons.drive_file_rename_outline, label: 'Rename Folder'),
      homeCardMenuItem(
        context,
        value: 'subfolder',
        icon: Icons.create_new_folder,
        label: 'New Subfolder',
        iconColor: AppColors.porchAmberOf(context),
      ),
      homeCardMenuItem(
        context,
        value: 'delete',
        icon: Icons.delete,
        label: 'Delete Folder…',
        iconColor: AppColors.negativeAccentOf(context),
        labelColor: AppColors.negativeAccentOf(context),
      ),
    ],
  ).then((value) {
    switch (value) {
      case 'rename':
        onFolderDialogAction(FolderDialogAction.rename, folder: folder);
        break;
      case 'subfolder':
        onFolderDialogAction(FolderDialogAction.create, parentId: folder.id);
        break;
      case 'delete':
        onFolderDialogAction(FolderDialogAction.delete, folder: folder);
        break;
    }
  });
}

class _FolderMenuButton extends StatelessWidget {
  const _FolderMenuButton({required this.folder, required this.onFolderDialogAction});

  final CharacterFolder folder;
  final void Function(FolderDialogAction action, {CharacterFolder? folder, String? parentId}) onFolderDialogAction;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.more_vert, size: 18, color: AppColors.iconSecondary(context)),
      tooltip: 'Folder actions (rename, delete)',
      visualDensity: VisualDensity.compact,
      onPressed: () {
        final box = context.findRenderObject() as RenderBox?;
        final pos = box?.localToGlobal(box.size.bottomLeft(Offset.zero)) ?? Offset.zero;
        _showFolderMenu(context, pos, folder, onFolderDialogAction);
      },
    );
  }
}
