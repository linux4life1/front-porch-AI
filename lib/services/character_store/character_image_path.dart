// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:path/path.dart' as p;

import 'character_row_codec.dart';

const characterVoiceRevisionDirectory = '.voice-cards';
final _revisionId = RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

/// Keep the ordinary filename as the stable character key. Only this
/// app-owned relative layout may be interpreted as containing a directory.
String storedCharacterImagePath(String path) {
  final parts = path.split(RegExp(r'[/\\]'));
  if (parts.length >= 3 &&
      parts[parts.length - 3] == characterVoiceRevisionDirectory &&
      _revisionId.hasMatch(parts[parts.length - 2]) &&
      parts.last.toLowerCase().endsWith('.png')) {
    return parts.sublist(parts.length - 3).join('/');
  }
  return toBasename(path);
}

String resolveStoredCharacterImage(String directory, String path) => p.joinAll([directory, ...storedCharacterImagePath(path).split('/')]);
