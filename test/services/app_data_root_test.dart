// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/storage.dart';

void main() {
  group('devDataRootOverride', () {
    test('reads the env variable and ignores blanks', () {
      expect(devDataRootOverride({'FRONT_PORCH_AI_DATA_DIR': '/tmp/isolated'}), '/tmp/isolated');
      expect(devDataRootOverride({'FRONT_PORCH_AI_DATA_DIR': '   '}), isNull);
      expect(devDataRootOverride({'FRONT_PORCH_AI_DATA_DIR': ''}), isNull);
      expect(devDataRootOverride(const {}), isNull);
    });
  });

  group('resolveAppDataRoot', () {
    test('the env override beats the saved pref and the default', () {
      expect(
        resolveAppDataRoot(
          override: '/tmp/iso',
          prefRoot: '/Users/me/Documents/FrontPorchAI',
          docsDir: '/Users/me/Documents',
          defaultRootName: 'FrontPorchAI',
        ),
        '/tmp/iso',
      );
    });

    test('the saved pref beats the default', () {
      expect(
        resolveAppDataRoot(override: null, prefRoot: '/custom/root', docsDir: '/Users/me/Documents', defaultRootName: 'FrontPorchAI-Beta'),
        '/custom/root',
      );
    });

    test('the default lives under Documents', () {
      expect(
        resolveAppDataRoot(override: null, prefRoot: null, docsDir: '/Users/me/Documents', defaultRootName: 'FrontPorchAI'),
        '/Users/me/Documents/FrontPorchAI',
      );
    });
  });
}
