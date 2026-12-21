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

// Guards issue #826: on Settings > Backend, once a managed engine is
// installed and current, both "Up to date" buttons had `onPressed: null` —
// a dead control until app restart. They must stay tappable, re-run the
// version check, and confirm via SnackBar, mirroring the app-updater
// button in General settings (app_system_section.dart).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/settings/tabs/backend/managed_backend_section.dart';
import 'package:front_porch_ai/ui/settings/tabs/backend/opencode_managed_section.dart';

import '../../golden/support/creator_test_support.dart';
import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_services.dart';
import '../../golden/support/golden_app.dart';

class FakeBackendManager extends ChangeNotifier implements BackendManager {
  FakeBackendManager({this.checking = false, this.remote = '1.84'});

  final bool checking;
  final String remote;
  int checks = 0;
  int downloads = 0;

  @override
  bool get isCheckingVersion => checking;
  @override
  String? get backendPath => '/fake/koboldcpp';
  @override
  String get localVersionDisplay => 'B1.84';
  @override
  String? get localVersion => '1.84';
  @override
  String? get remoteVersion => remote;
  @override
  bool get isUpdateAvailable => remote != '1.84';
  @override
  bool get isDownloading => false;
  @override
  double get downloadProgress => 0;
  @override
  String? get versionError => null;
  @override
  String? get error => null;
  @override
  Future<void> checkForUpdates() async => checks++;
  @override
  Future<void> downloadBackend() async => downloads++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ModelsFake extends FakeModelManager {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #models) return <FileSystemEntity>[];
    return super.noSuchMethod(invocation);
  }
}

class _HardwareFake extends FakeHardwareService {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #freeBeforeEngine) return null;
    if (invocation.memberName == #readFreeMemory) {
      return Future<dynamic>.value(null);
    }
    return super.noSuchMethod(invocation);
  }
}

class _KoboldFake extends FakeKoboldService {
  // `phase` is an extension getter resolved from isRunning/isStarting, so
  // the inherited false/false pair already reports KoboldPhase.stopped.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #freeBeforeLaunch) return null;
    return super.noSuchMethod(invocation);
  }
}

/// A closet whose installed OpenCode equals the app pin, so the section
/// resolves to the reported "Up to date" state.
Future<OpenCodeManager> _seededOpenCode() async {
  final root = await Directory.systemTemp.createTemp('fpai826closet');
  final mgr = OpenCodeManager(rootPath: root.path);
  final binDir = mgr.closet.binDir;
  await Directory(binDir).create(recursive: true);
  await File(p.join(binDir, kOpenCodeVersionFileName)).writeAsString(
    jsonEncode({'version': kOpenCodePinnedVersion, 'size': 60686185}),
  );
  await mgr.refreshInstalled();
  return mgr;
}

Widget _host(
  StorageService storage,
  BackendManager backend,
  OpenCodeManager openCode,
) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<LLMProvider>(create: (_) => FakeLLMProvider()),
      ChangeNotifierProvider<ChatService>(create: (_) => FakeChatService()),
      ChangeNotifierProvider<ModelManager>(create: (_) => _ModelsFake()),
      ChangeNotifierProvider<HardwareService>(create: (_) => _HardwareFake()),
      ChangeNotifierProvider<KoboldService>(create: (_) => _KoboldFake()),
      ChangeNotifierProvider<BackendManager>.value(value: backend),
      ChangeNotifierProvider<OpenCodeManager>.value(value: openCode),
    ],
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ManagedBackendSection(
            selectedModelPath: null,
            localPresets: const [],
            onModelSelected: (_) {},
            onVisionChanged: () {},
            onScanPresets: () {},
            onKcppsChanged: (_) {},
            onKcppsExternalClear: () {},
            onKcppsBrowsePicked: (_) {},
            onKcppsModelStatusChanged: (_) {},
            onPresetsSaved: () {},
            onToggleBackend: () {},
            kcppsModelExists: false,
          ),
          const OpenCodeManagedSection(),
        ],
      ),
    ),
  );
}

void main() {
  setupPathProviderMock();

  testWidgets(
    'installed+current: both update buttons stay tappable, tap re-checks and confirms (#826)',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      addTearDown(storage.dispose);
      final backend = FakeBackendManager();
      addTearDown(backend.dispose);
      // Real file I/O only completes inside runAsync (fake-async zone).
      final openCode = (await tester.runAsync(_seededOpenCode))!;
      addTearDown(openCode.dispose);

      await pumpGolden(
        tester,
        _host(storage, backend, openCode),
        brightness: Brightness.dark,
        surface: const Size(1440, 1500),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Koboldcpp Backend'), findsOneWidget);
      expect(find.text('OpenCode (Waifu Coder)'), findsOneWidget);

      final koboldButton = find
          .widgetWithText(ElevatedButton, 'Up to date')
          .first;
      final openCodeButton = find.byKey(const Key('opencode-upgrade-tap'));
      expect(
        tester.widget<ElevatedButton>(koboldButton).onPressed,
        isNotNull,
        reason:
            'Kobold "Up to date" must re-check on tap, not sit disabled (#826)',
      );
      expect(
        tester.widget<ElevatedButton>(openCodeButton).onPressed,
        isNotNull,
        reason: 'OpenCode "Up to date" must re-check on tap, not sit disabled (#826)',
      );

      await tester.tap(koboldButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(backend.checks, 1, reason: 'tap must run the version check again');
      expect(find.text('You are up to date.'), findsOneWidget);

      // Expire the Kobold confirmation before the OpenCode tap so the next
      // assertion can only be satisfied by the OpenCode button's own SnackBar
      // (hostile review, PR #841: back-to-back taps shared one confirmation).
      // Pumping past the default 4s display timeout beats clearSnackBars(),
      // whose exit animation kept the text hittable under the fake clock.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('You are up to date.'), findsNothing);

      await tester.tap(openCodeButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('You are up to date.'),
        findsOneWidget,
        reason: 'OpenCode tap must show its own confirmation',
      );
    },
  );

  testWidgets(
    'update-available and checking states keep their prior behaviour',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      addTearDown(storage.dispose);
      final backend = FakeBackendManager(remote: '1.85');
      addTearDown(backend.dispose);
      final openCode = (await tester.runAsync(_seededOpenCode))!;
      addTearDown(openCode.dispose);

      await pumpGolden(
        tester,
        _host(storage, backend, openCode),
        brightness: Brightness.dark,
        surface: const Size(1440, 1500),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 400));

      final updateButton = find.widgetWithText(
        ElevatedButton,
        'Update to v1.85',
      );
      expect(updateButton, findsOneWidget);
      await tester.tap(updateButton);
      await tester.pump();
      expect(
        backend.downloads,
        1,
        reason: 'update-available tap must download, not re-check',
      );
      expect(backend.checks, 0);

      // While a check runs the Kobold row shows the spinner instead of a
      // second tap target; this path predates #826 and must not change.
      await tester.pumpWidget(const SizedBox.shrink());
      final checking = FakeBackendManager(checking: true);
      addTearDown(checking.dispose);
      await pumpGolden(
        tester,
        _host(storage, checking, openCode),
        brightness: Brightness.dark,
        surface: const Size(1440, 1500),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.descendant(
          of: find.byType(ManagedBackendSection),
          matching: find.widgetWithText(ElevatedButton, 'Up to date'),
        ),
        findsNothing,
        reason: 'checking state replaces the Kobold button with the spinner',
      );
      expect(find.byType(CircularProgressIndicator), findsWidgets);
    },
  );
}
