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

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/storage/settings/realism_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<RealismSettings> settings() async {
    final s = RealismSettings();
    s.initializeBase(await SharedPreferences.getInstance(), () {});
    s.load();
    return s;
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('detection is ON by default', () async {
    final s = await settings();

    expect(
      s.sceneGuestDetectionEnabled,
      isTrue,
      reason:
          'this is existing behaviour — a default of false would silently '
          'remove a feature from every install that never asked for that',
    );
  });

  test('turning it off persists', () async {
    final s = await settings();
    await s.setSceneGuestDetectionEnabled(false);

    expect(s.sceneGuestDetectionEnabled, isFalse);

    final reloaded = await settings();
    expect(reloaded.sceneGuestDetectionEnabled, isFalse);
  });

  test('a stored false survives, a missing key means on', () async {
    SharedPreferences.setMockInitialValues({'scene_guest_detection_enabled': false});
    expect((await settings()).sceneGuestDetectionEnabled, isFalse);

    SharedPreferences.setMockInitialValues({});
    expect((await settings()).sceneGuestDetectionEnabled, isTrue);
  });
}
