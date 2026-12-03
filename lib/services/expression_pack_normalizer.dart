// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'expression_pack_base_check.dart';

({Uint8List bytes, int width, int height})? normalizePackBase(
  Uint8List raw, {
  void Function(PackBaseRefusal refusal)? onRefused,
}) {
  final verdict = inspectPackBase(raw);
  if (verdict.size == null) {
    final refusal = verdict.refusal;
    if (refusal != null) onRefused?.call(refusal);
    return null;
  }
  try {
    return _normalized(raw);
  } catch (e) {
    debugPrint('[ExpressionPack] base picture could not be decoded: $e');
    return null;
  }
}

({Uint8List bytes, int width, int height})? _normalized(Uint8List raw) {
  final decoded = img.decodePng(raw);
  if (decoded == null) return null;
  final isLandscape = decoded.width >= decoded.height;
  final scale = 768 / (isLandscape ? decoded.width : decoded.height);
  int snap(num v) => ((v / 64).round() * 64).clamp(320, 768).toInt();
  final width = isLandscape ? 768 : snap(decoded.width * scale);
  final height = isLandscape ? snap(decoded.height * scale) : 768;
  final resized = img.copyResize(decoded, width: width, height: height, interpolation: img.Interpolation.cubic);
  return (bytes: img.encodePng(resized), width: width, height: height);
}
