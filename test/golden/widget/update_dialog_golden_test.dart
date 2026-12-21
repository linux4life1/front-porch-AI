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

@Tags(['golden'])
@TestOn('linux')
library;

// T2 batch C, row 13 — UpdateDialog, the self-update prompt. The dialog is a
// three-stage Consumer<UpdateService> (prompt / downloading / ready-to-install);
// these two bodies pin the prompt stage (the ledger row) and the downloading
// stage, which together cover the service-flag branch split. The pre-#788
// version of the prompt stage is in git history as one body of
// dialogs_golden_test.dart; this file runs on the REBUILT harness and keeps
// the orphaned `dialogs` baseline group so the regenerated PNGs overwrite it
// in place.
//
// DETERMINISM: the downloading body seeds downloadProgress 0.5 so the
// LinearProgressIndicator is determinate — a zero value would render the
// indeterminate (perpetually animating) bar and block pumpAndSettle. The
// ready-to-install stage is deliberately NOT covered: it branches on
// Platform.isLinux for its copy, and a platform-keyed string in a Linux-only
// baseline pins less than it looks.
//
// STORAGE: FakeUpdateService (fakes.dart) supplies every build-time read the
// Consumer makes: downloadComplete, downloading, displayCurrentVersion,
// displayLatestVersion, releaseNotes, downloadProgress. The release notes go
// through the real MarkdownBody, so the changelog card's typography is pinned
// too.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/ui/dialogs/update_dialog.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result.
  setupPathProviderMock();

  testWidgets('UpdateDialog — prompt stage', (tester) async {
    final updateService = FakeUpdateService(
      updateAvailable: true,
      latestVersion: '0.9.1',
      releaseNotes: "## What's New\n- Realism Engine improvements\n- Bug fixes",
    );
    addTearDown(updateService.dispose);

    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<UpdateService>.value(
        value: updateService,
        child: const UpdateDialog(),
      ),
      group: 'dialogs',
      name: 'update_dialog_prompt',
      surface: const Size(620, 720),
    );
    expect(find.byType(UpdateDialog), findsOneWidget);
    expect(find.text('Update Available'), findsOneWidget);
    // The changelog card header carries the fake's latest version.
    expect(find.text("What's New in v0.9.1"), findsOneWidget);
    expect(find.text('Support on Ko-fi'), findsOneWidget);
    expect(find.text('Not Now'), findsOneWidget);
  });

  testWidgets('UpdateDialog — downloading stage', (tester) async {
    final updateService = FakeUpdateService(
      downloading: true,
      // Determinate on purpose: 0 would render the animating indeterminate
      // bar and block pumpAndSettle (file header).
      downloadProgress: 0.5,
    );
    addTearDown(updateService.dispose);

    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<UpdateService>.value(
        value: updateService,
        child: const UpdateDialog(),
      ),
      group: 'dialogs',
      name: 'update_dialog_downloading',
      surface: const Size(520, 360),
    );
    expect(find.byType(UpdateDialog), findsOneWidget);
    expect(find.text('Downloading Update...'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('UpdateDialog — stays bounded on a wide desktop window', (tester) async {
    // Issue #824: the prompt's full-width Ko-fi button asks IntrinsicWidth for
    // double.infinity, and AlertDialog has no max width by default, so the
    // dialog stretched to the window width. The constraints cap it at 560.
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final updateService = FakeUpdateService(
      updateAvailable: true,
      latestVersion: '0.9.1',
      releaseNotes: "## What's New\n- Realism Engine improvements",
    );
    addTearDown(updateService.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<UpdateService>.value(
        value: updateService,
        child: const MaterialApp(home: Scaffold(body: UpdateDialog())),
      ),
    );
    await tester.pumpAndSettle();

    final surface = tester.getSize(find.ancestor(of: find.text('Update Available'), matching: find.byType(Material)).first);
    expect(surface.width, lessThanOrEqualTo(560));
    expect(find.text('Update Available'), findsOneWidget);
    expect(find.text('Support on Ko-fi'), findsOneWidget);
  });
}
