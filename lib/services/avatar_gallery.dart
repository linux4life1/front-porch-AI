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

import 'dart:convert';

import 'package:front_porch_ai/models/models.dart';

List<AvatarImage> looksFrom(List<AvatarImage>? avatarImages) =>
    (avatarImages ?? const <AvatarImage>[]).where((a) => a.isLook).toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

List<AvatarImage> expressionsFrom(List<AvatarImage>? avatarImages) =>
    (avatarImages ?? const <AvatarImage>[]).where((a) => !a.isLook).toList();

const String kPortraitFaceId = '__portrait__';

List<String> buildFaceRing({required List<AvatarImage> looks, required bool hasImagePath, AvatarImage? favorite}) {
  final ring = <String>[];
  void add(String id) {
    if (id.isNotEmpty && !ring.contains(id)) ring.add(id);
  }

  if (favorite != null) {
    add(favorite.id); // star leads (default face), look or expression
  } else if (hasImagePath) {
    add(kPortraitFaceId);
  }
  if (hasImagePath) add(kPortraitFaceId);
  for (final l in looks) {
    add(l.id);
  }
  return ring;
}

String? flipFace(List<String> ring, String? currentFaceId, int delta) {
  if (ring.isEmpty) return null;
  final i = ring.indexOf(currentFaceId ?? '');
  if (i < 0) return delta >= 0 ? ring.first : ring.last;
  final n = ring.length;
  return ring[((i + delta) % n + n) % n];
}

class FaceDisplay {
  final AvatarImage? image;

  final int position;

  final int total;

  final bool showChevrons;

  const FaceDisplay({required this.image, required this.position, required this.total, required this.showChevrons});

  static const FaceDisplay empty = FaceDisplay(image: null, position: 0, total: 0, showChevrons: false);
}

FaceDisplay resolveFaceDisplay({
  required List<String> ring,
  required List<AvatarImage> allImages,
  String? selectedFaceId,
}) {
  if (ring.isEmpty) return FaceDisplay.empty;
  final current = (selectedFaceId != null && ring.contains(selectedFaceId)) ? selectedFaceId : ring.first;
  AvatarImage? image;
  if (current != kPortraitFaceId) {
    for (final a in allImages) {
      if (a.id == current) {
        image = a;
        break;
      }
    }
  }
  return FaceDisplay(
    image: image,
    position: ring.indexOf(current) + 1,
    total: ring.length,
    showChevrons: ring.length > 1,
  );
}

Map<String, String> decodeSelectedLooks(String? raw) {
  if (raw == null || raw.isEmpty) return <String, String>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return <String, String>{};
    final out = <String, String>{};
    decoded.forEach((k, v) {
      if (k is String && v is String && k.isNotEmpty && v.isNotEmpty) {
        out[k] = v;
      }
    });
    return out;
  } catch (_) {
    return <String, String>{};
  }
}

String? encodeSelectedLooks(Map<String, String> selection) => selection.isEmpty ? null : jsonEncode(selection);
