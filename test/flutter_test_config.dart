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

// flutter_test auto-discovers this file and runs [testExecutable] around every

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  GoogleFonts.config.allowRuntimeFetching = false;

  await _loadFont('Roboto', const [
    'test/golden/fonts/Roboto-Regular.ttf',
    'test/golden/fonts/Roboto-Bold.ttf',
  ]);
  await _loadFont('Fraunces', const [
    'test/golden/fonts/Fraunces-SemiBold.ttf',
  ]);
  await _loadFont('Fraunces-SemiBold', const [
    'test/golden/fonts/Fraunces-SemiBold.ttf',
  ]);
  // Inter: the app's production font (pubspec's default UiFont). The golden
  // harness pumps the REAL AppTheme, whose text theme asks for family 'Inter',
  // so the goldens lock production typography. Same committed TTFs the app
  // ships (assets/fonts/inter/, declared in pubspec.yaml); flutter_test does
  // not apply the pubspec font manifest on its own, hence the explicit load.
  await _loadFont('Inter', const [
    'assets/fonts/inter/Inter-Regular.ttf',
    'assets/fonts/inter/Inter-Medium.ttf',
    'assets/fonts/inter/Inter-SemiBold.ttf',
    'assets/fonts/inter/Inter-Bold.ttf',
    'assets/fonts/inter/Inter-Italic.ttf',
  ]);
  // MaterialIcons: the family every Icons.* glyph asks for. Without it the
  // goldens render a tofu box per icon — pixels still catch layout drift but
  // pin no glyph identity, so a swapped or missing icon would go uncaught.
  // Committed from the Flutter SDK's own artifact
  // (<sdk>/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf,
  // Flutter 3.47.8 stable, revision 737ba8f885; the font is Apache 2.0 like
  // the rest of the Flutter-bundled families and does not change between
  // patch releases). Regenerate the baselines after touching this file:
  // every PNG containing an Icon() changes.
  await _loadFont('MaterialIcons', const [
    'test/golden/fonts/MaterialIcons-Regular.otf',
  ]);

  await testMain();
}

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final file = File(path);
    if (file.existsSync()) {
      loader.addFont(Future.value(file.readAsBytesSync().buffer.asByteData()));
    }
  }
  await loader.load();
}
