// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../settings_base.dart';

mixin ClassicTrustSetting on SettingsBase {
  static const _key = 'classic_trust_enabled';

  bool get classicTrustEnabled => prefs?.getBool(k(_key)) ?? false;

  Future<void> setClassicTrustEnabled(bool value) async {
    await prefs?.setBool(k(_key), value);
    notify();
  }
}
