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

import 'dart:async';

import 'package:flutter/foundation.dart';

enum ImageSourceKind {
  studio('studio', 'Studio'),
  edit('edit', 'Edits'),
  creator('creator', 'Character creator'),
  chat('chat', 'Chat'),
  guest('guest', 'Guests'),
  story('story', 'Story Studio');

  const ImageSourceKind(this.key, this.label);

  final String key;

  final String label;

  static ImageSourceKind? fromKey(String? key) {
    for (final kind in values) {
      if (kind.key == key) return kind;
    }
    return null;
  }
}

@immutable
class ImageSource {
  const ImageSource(this.kind, [this.subject = '']);

  final ImageSourceKind kind;
  final String subject;

  String get line => switch (kind) {
    ImageSourceKind.studio => 'Image Studio · Create',
    ImageSourceKind.edit => 'Image Studio · Edit',
    ImageSourceKind.creator => _with('Character creator'),
    ImageSourceKind.chat => subject.isEmpty ? 'Chat' : 'Chat with $subject',
    ImageSourceKind.guest => _with('Guest portrait'),
    ImageSourceKind.story => _with('Story Studio'),
  };

  String _with(String what) => subject.isEmpty ? what : '$what · $subject';
}

const Symbol _zoneKey = #fpai_image_source;

Future<T> withImageSource<T>(ImageSource source, Future<T> Function() body) =>
    runZoned(body, zoneValues: {_zoneKey: source});

ImageSource? get currentImageSource => Zone.current[_zoneKey] as ImageSource?;
