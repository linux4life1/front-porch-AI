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
// Sharing Places (worlds) to The Stoop — the upload wizard's Places section
// and the publish call. Worlds ride the same card endpoints as `type: 'WORLD'`
// (payload = the .fpworld envelope, cover image attached as the card avatar)
// and go through the SAME moderation pipeline as characters.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/utils/world_cover.dart';

Future<String?> publishStoopWorld({
  required BackporchApi api,
  required WorldRepository repo,
  required String accessToken,
  required World world,
  required String name,
  required String summary,
  required bool nsfw,
  required List<String> tags,
  required String originalCreator,
  bool commentsEnabled = false,
}) async {
  final cover = decodeWorldCoverBytes(world.coverImage);
  if (cover == null) {
    return 'This place needs a cover image before it can be shared.';
  }
  final isPng = (world.coverImage ?? '').startsWith('data:image/png');

  final card = repo.fpWorldJson(world);
  final rawMeta = card['meta'];
  final meta = <String, dynamic>{
    if (rawMeta is Map)
      for (final e in rawMeta.entries) e.key.toString(): e.value,
  };
  meta['sourceId'] = world.sourceId ?? world.id;
  card['meta'] = meta;

  final completeness = StoopCardCompleteness.assess(card, 'WORLD');
  if (completeness.incomplete) {
    return completeness.message;
  }

  final result = await api.uploadCharacter(
    accessToken: accessToken,
    payload: {
      'name': name,
      'summary': summary,
      'type': 'WORLD',
      'nsfw': nsfw,
      'commentsEnabled': commentsEnabled,
      'tags': tags,
      'card': card,
      'changelog': 'Initial upload',
      'originalCreator': originalCreator,
    },
    avatarBytes: cover,
    avatarFilename: isPng ? 'cover.png' : 'cover.jpg',
  );
  StoopCommentsOptIn.instance.setPublished(result.id, commentsEnabled);
  return null;
}

Widget stoopWorldCoverPreview(BuildContext context, {required Uint8List? coverBytes, double size = 96}) {
  if (coverBytes != null) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(coverBytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
    );
  }
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: stoopAmberSoft(context), borderRadius: BorderRadius.circular(12)),
    child: Icon(Icons.landscape_rounded, size: size.isFinite ? size * 0.45 : 44, color: stoopAmberText(context)),
  );
}

class StoopWorldsPickSection extends StatefulWidget {
  final String query;
  final String? selectedWorldId;
  final ValueChanged<World> onSelect;
  const StoopWorldsPickSection({super.key, required this.query, required this.selectedWorldId, required this.onSelect});

  @override
  State<StoopWorldsPickSection> createState() => _StoopWorldsPickSectionState();
}

class _StoopWorldsPickSectionState extends State<StoopWorldsPickSection> {
  final Map<String, Uint8List?> _coverCache = {};

  Uint8List? _coverFor(World w) => _coverCache.putIfAbsent(w.id, () => decodeWorldCoverBytes(w.coverImage));

  @override
  Widget build(BuildContext context) {
    final places = context.read<WorldRepository>().placeWorlds;
    final worlds = places
        .where((w) => w.coverImage != null && w.coverImage!.isNotEmpty)
        .where((w) => widget.query.isEmpty || w.name.toLowerCase().contains(widget.query))
        .toList();
    if (worlds.isEmpty) {
      if (widget.query.isNotEmpty) return const SizedBox.shrink();
      if (places.isNotEmpty) {
        return _noticeBanner(
          context,
          badge: 'NEEDS COVER ART',
          body:
              'Your places need a cover image before they can be shared — '
              'it’s what moderators review and what every tile shows. Open '
              'Worlds, edit a place, add its art, and it’ll appear here.',
        );
      }
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Places',
            style: TextStyle(color: stoopCream2(context), fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 150,
            childAspectRatio: 0.78,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: worlds.length,
          itemBuilder: (context, i) => _worldTile(worlds[i]),
        ),
      ],
    );
  }

  Widget _noticeBanner(BuildContext context, {required String badge, required String body}) {
    final amber = stoopAmberText(context);
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: stoopCardGradient(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stoopAmber.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.landscape_rounded, color: amber, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Places',
                      style: TextStyle(color: stoopCream(context), fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(gradient: stoopAmberGradient, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: AppColors.stoopAmberInk,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(body, style: TextStyle(color: stoopMute(context), fontSize: 12, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _worldTile(World world) {
    final selected = widget.selectedWorldId == world.id;
    final accent = AppColors.stoopAmberDeep;
    return GestureDetector(
      onTap: () => widget.onSelect(world),
      child: Container(
        decoration: BoxDecoration(
          gradient: stoopCardGradient(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? accent : stoopBorder(context), width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _coverFor(world) == null
                  ? stoopWorldCoverPreview(context, coverBytes: null, size: double.infinity)
                  : Image.memory(_coverFor(world)!, fit: BoxFit.cover, gaplessPlayback: true),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                world.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: stoopCream(context), fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
