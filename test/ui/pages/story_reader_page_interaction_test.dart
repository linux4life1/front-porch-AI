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
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/story_reader_page.dart';

import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_storage.dart';

class _FakeStoryRepository extends ChangeNotifier implements StoryRepository {
  @override
  final List<StoryProject> projects = [];
  @override
  StoryProject? getById(String id) {
    for (final p in projects) {
      if (p.dbId == id) return p;
    }
    return null;
  }

  @override
  Future<void> saveProject(StoryProject project) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _mockAudioChannels() {
  for (final name in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(name),
      (MethodCall call) async => null,
    );
  }
}

String _para(String seed) => List.filled(
  6,
  '$seed The porch light hums and the night leans in close, '
  'carrying the smell of rain on warm boards.',
).join(' ');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('reader page-turn chevrons and TOC drawer actually work', (tester) async {
    _mockAudioChannels();
    await tester.binding.setSurfaceSize(const Size(700, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeStoryRepository();
    final tts = FakeTtsService();
    final storage = FakeStorageService();
    addTearDown(repo.dispose);
    addTearDown(tts.dispose);
    addTearDown(storage.dispose);

    final project = StoryProject(title: 'Seam Probe Story', dbId: 'p1')
      ..acts = [StoryAct(number: 1, title: 'Act of Proof', description: 'It begins.')]
      ..scenes = {
        0: [StoryScene(number: 1, title: 'The Porch Swing'), StoryScene(number: 2, title: 'The Long Night')],
      }
      ..beats = {
        '0-0': [StoryBeat(number: 1)],
        '0-1': [StoryBeat(number: 1)],
      }
      ..prose = {'0-0-0': BeatProse(final_: _para('Swing.')), '0-1-0': BeatProse(final_: _para('Night.'))};
    repo.projects.add(project);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StoryRepository>.value(value: repo),
          ChangeNotifierProvider<TtsService>.value(value: tts),
          ChangeNotifierProvider<StorageService>.value(value: storage),
        ],
        child: MaterialApp(home: StoryReaderPage(projectId: project.dbId!)),
      ),
    );
    Future<void> frames() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
    }

    await frames();

    expect(find.text('A Porch Story'), findsOneWidget, reason: 'title page did not render');
    expect(find.textContaining('Page 1 /'), findsOneWidget, reason: 'the nav pill must start on page 1');

    await tester.tap(find.byIcon(Icons.chevron_right));
    await frames();
    await frames();
    expect(
      find.textContaining('Page 2 /'),
      findsOneWidget,
      reason:
          'tapping the next chevron must advance the nav pill — a '
          'seam that eats this tap is exactly what this net exists for',
    );

    await tester.tap(find.byTooltip('Contents'));
    await frames();
    expect(find.text('The Porch Swing'), findsOneWidget, reason: 'TOC drawer must list the first scene');
    expect(find.text('The Long Night'), findsOneWidget, reason: 'TOC drawer must list the second scene');

    await tester.tap(find.text('The Long Night'));
    await frames();
    await frames();
    expect(find.text('The Porch Swing'), findsNothing, reason: 'the TOC drawer must close after jumping');
    expect(find.textContaining('Page 1 /'), findsNothing, reason: 'jumping to the second scene must move off page 1');
  });

  testWidgets('without GStreamer the reader builds no player and says why', (tester) async {
    _mockAudioChannels();
    AudioPlayback.debugReset();
    AudioPlayback.debugProbeOverride = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('front_porch_ai/audio_support'),
      (MethodCall call) async => call.method == 'canPlay' ? false : null,
    );
    addTearDown(() {
      AudioPlayback.debugReset();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('front_porch_ai/audio_support'),
        null,
      );
    });
    await tester.binding.setSurfaceSize(const Size(700, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeStoryRepository();
    final tts = FakeTtsService();
    final storage = FakeStorageService()..ttsSettings.setTtsEnabled(true);
    addTearDown(repo.dispose);
    addTearDown(tts.dispose);
    addTearDown(storage.dispose);

    final project = StoryProject(title: 'Quiet Story', dbId: 'p2')
      ..acts = [StoryAct(number: 1, title: 'Act', description: 'Begins.')]
      ..scenes = {
        0: [StoryScene(number: 1, title: 'The Porch Swing')],
      }
      ..beats = {
        '0-0': [StoryBeat(number: 1)],
      }
      ..prose = {'0-0-0': BeatProse(final_: _para('Swing.'))};
    repo.projects.add(project);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StoryRepository>.value(value: repo),
          ChangeNotifierProvider<TtsService>.value(value: tts),
          ChangeNotifierProvider<StorageService>.value(value: storage),
        ],
        child: MaterialApp(home: StoryReaderPage(projectId: project.dbId!)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text(AudioPlayback.missingMessage),
      findsOneWidget,
      reason: 'read-aloud must say which package is missing',
    );
  });
}
