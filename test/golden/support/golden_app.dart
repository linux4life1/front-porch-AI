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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const Key _rootKey = Key('golden-root');

Future<void> pumpGolden(
  WidgetTester tester,
  Widget child, {
  required Brightness brightness,
  required Size surface,
  bool settle = true,
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: brightness, fontFamily: 'Roboto', useMaterial3: true),
      home: RepaintBoundary(
        key: _rootKey,
        child: Scaffold(
          body: Center(
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await _precacheMountedImages(tester);
  await tester.pump();
}

Future<void> _precacheMountedImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await precacheImage(image.image, element, onError: (_, _) {});
    }
  });
}

Future<void> expectThemedGoldens(
  WidgetTester tester, {
  Widget? child,
  Widget Function()? childBuilder,
  required String group,
  required String name,
  Size surface = const Size(420, 220),
  bool settle = true,
  Future<void> Function(WidgetTester tester)? afterPump,
}) async {
  assert(child != null || childBuilder != null, 'Provide either child or childBuilder.');
  for (final brightness in Brightness.values) {
    final mode = brightness == Brightness.light ? 'light' : 'dark';
    await pumpGolden(
      tester,
      childBuilder != null ? childBuilder() : child!,
      brightness: brightness,
      surface: surface,
      settle: settle,
    );
    if (afterPump != null) {
      await afterPump(tester);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(find.byKey(_rootKey), matchesGoldenFile('_goldens/$group/$name.$mode.png'));
  }
}
