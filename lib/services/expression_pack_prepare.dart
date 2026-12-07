// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'expression_pack_base_check.dart';
import 'expression_pack_convert.dart';
import 'expression_pack_service.dart';

typedef PackBase = ({Uint8List bytes, int width, int height, bool converted});

const String kPackConvertedNote = 'Converted your portrait to PNG for the pack.';

const _formats = PackBaseRefusal('Please use a PNG, JPEG or still WebP picture.');

Future<PackBase?> preparePackBase(Uint8List raw, {void Function(PackBaseRefusal refusal)? onRefused}) async {
  var png = raw;
  var converted = false;
  switch (packPictureKind(raw)) {
    case PackPictureKind.png:
      break;
    case PackPictureKind.jpeg || PackPictureKind.webp:
      final made = await convertPackBase(raw);
      final refusal = made.refusal;
      if (refusal != null) {
        onRefused?.call(refusal);
        return null;
      }
      png = made.png!;
      converted = true;
    case PackPictureKind.other:
      onRefused?.call(_formats);
      return null;
  }
  final base = normalizePackBase(png, onRefused: onRefused);
  if (base == null) return null;
  return (bytes: base.bytes, width: base.width, height: base.height, converted: converted);
}
