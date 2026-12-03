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

import 'package:front_porch_ai/models/world.dart';
import 'package:front_porch_ai/utils/world_cover.dart';

class SceneBackdrop {
  const SceneBackdrop({required this.placeId, required this.placeName, required this.cover});

  final String placeId;

  final String placeName;

  final String cover;

  int get version => cover.hashCode;

  @override
  bool operator ==(Object other) =>
      other is SceneBackdrop && other.placeId == placeId && other.placeName == placeName && other.cover == cover;

  @override
  int get hashCode => Object.hash(placeId, placeName, version);
}

SceneBackdrop? sceneBackdropOf(List<World> chain) {
  for (final world in chain) {
    final cover = world.coverImage;
    if (cover == null || !isWorldCoverDataUrl(cover)) continue;
    return SceneBackdrop(placeId: world.id, placeName: world.name, cover: cover.trim());
  }
  return null;
}

const String kSceneBackdropRoute = '/api/worlds/cover';

Map<String, Object?> sceneBackdropWire(SceneBackdrop backdrop, {String? condition}) => {
  'placeId': backdrop.placeId,
  'placeName': backdrop.placeName,
  'url':
      '$kSceneBackdropRoute?id=${Uri.encodeQueryComponent(backdrop.placeId)}'
      '&v=${backdrop.version}',
  'condition': condition,
};

const Set<String> kSceneBackdropTypes = {'image/jpeg', 'image/png', 'image/webp', 'image/gif'};

({List<int> bytes, String contentType})? sceneBackdropBytes(String cover) {
  final bytes = decodeWorldCoverBytes(cover);
  if (bytes == null) return null;
  final head = cover.trimLeft();
  final semicolon = head.indexOf(';');
  var contentType = 'image/jpeg';
  if (head.startsWith('data:') && semicolon > 5) {
    final declared = head.substring(5, semicolon).trim().toLowerCase();
    if (kSceneBackdropTypes.contains(declared)) contentType = declared;
  }
  return (bytes: bytes, contentType: contentType);
}
