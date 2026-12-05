// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

Future<void> doubleTapNoFrame(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.tap(button, warnIfMissed: false);
}
