// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/services.dart';

String piperVoiceLabel(String key, Iterable<PiperVoice> catalog) {
  for (final v in catalog) {
    if (v.key != key) continue;
    final place = v.countryEnglish.isEmpty ? v.languageEnglish : '${v.languageEnglish} (${v.countryEnglish})';
    final parts = [v.name, place, v.quality].where((s) => s.isNotEmpty);
    return parts.isEmpty ? key : parts.join(', ');
  }
  return key;
}
