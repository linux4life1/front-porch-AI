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

import '../settings_base.dart';

mixin ClassicLustSetting on SettingsBase {
  static const _key = 'classic_lust_enabled';

  bool get classicLustEnabled => prefs?.getBool(k(_key)) ?? false;

  bool get heatEnabled => !classicLustEnabled;

  Future<void> setClassicLustEnabled(bool value) async {
    await prefs?.setBool(k(_key), value);
    notify();
  }
}
