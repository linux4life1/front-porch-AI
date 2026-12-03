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

import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/utils/utils.dart';

class AvatarTile extends StatelessWidget {
  const AvatarTile({
    super.key,
    required this.imageFile,
    required this.starred,
    required this.onStar,
    this.caption,
    this.onDelete,
    this.onTap,
    this.badge,
    this.badgeColor,
    this.highlighted = false,
    this.actionLabel,
    this.onAction,
    this.onCaptionTap,
    this.imageVersion = 0,
    this.deleteTooltip = 'Delete',
  });

  final File imageFile;

  final int imageVersion;

  final String? caption;

  final bool starred;

  final VoidCallback onStar;

  final VoidCallback? onDelete;

  final String deleteTooltip;

  final VoidCallback? onTap;

  final String? badge;

  final Color? badgeColor;

  final bool highlighted;

  final String? actionLabel;
  final VoidCallback? onAction;

  final VoidCallback? onCaptionTap;

  @override
  Widget build(BuildContext context) {
    final ring = badgeColor ?? AppColors.formAccentOf(context);
    final scrim = InkColors.dimOf(context, 0.55, 0.42);
    const onScrim = InkColors.onImage;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted ? ring : AppColors.borderOf(context).withValues(alpha: 0.6),
          width: highlighted ? 2 : 1,
        ),
        boxShadow: highlighted ? [BoxShadow(color: ring.withValues(alpha: 0.25), blurRadius: 10)] : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              imageFile,
              key: ValueKey('${imageFile.path}#$imageVersion'),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: false,
              cacheWidth: kPortraitGalleryDecodeWidth,
              errorBuilder: (_, _, _) => Container(
                color: AppColors.surfaceContainerOf(context),
                child: Icon(Icons.image_not_supported_outlined, color: AppColors.iconSecondary(context), size: 30),
              ),
            ),

            if (onTap != null)
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(onTap: onTap),
                ),
              ),

            Positioned(
              top: 5,
              left: 5,
              child: _circleButton(
                icon: starred ? Icons.star_rounded : Icons.star_border_rounded,
                tooltip: starred ? 'Canonical avatar' : 'Set as canonical avatar',
                onTap: onStar,
                bg: starred ? AppColors.formAccentOf(context) : scrim,
                fg: onScrim,
              ),
            ),

            if (onDelete != null)
              Positioned(
                top: 5,
                right: 5,
                child: _circleButton(
                  icon: Icons.close_rounded,
                  tooltip: deleteTooltip,
                  onTap: onDelete!,
                  bg: scrim,
                  fg: onScrim,
                ),
              ),

            if (badge != null)
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: ring, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    badge!,
                    style: TextStyle(color: onScrim, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
              ),

            if (caption != null) Positioned(left: 0, right: 0, bottom: 0, child: _caption(context, scrim, onScrim)),

            if (actionLabel != null && onAction != null)
              Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                child: Material(
                  color: scrim,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onAction,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit_outlined, size: 12, color: onScrim),
                          const SizedBox(width: 4),
                          Text(
                            actionLabel!,
                            style: TextStyle(color: onScrim, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _caption(BuildContext context, Color scrim, Color onScrim) {
    final content = Container(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, scrim],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              caption!,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: onScrim, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
          if (onCaptionTap != null) ...[
            const SizedBox(width: 3),
            Icon(Icons.expand_more_rounded, size: 14, color: onScrim),
          ],
        ],
      ),
    );
    if (onCaptionTap == null) return IgnorePointer(child: content);
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onCaptionTap, child: content),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    required Color bg,
    required Color fg,
  }) {
    return Material(
      color: bg,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        iconSize: 15,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
        icon: Icon(icon, color: fg),
      ),
    );
  }
}
