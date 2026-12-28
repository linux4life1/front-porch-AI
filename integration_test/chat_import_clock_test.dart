// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// E2E: a lived-in .fpchat import lands on the package's head clock and live
// scalars, through the real app boot and the real import door.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/legacy.dart';

import 'package:front_porch_ai/main.dart' as app;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';
import 'package:front_porch_ai/ui/pages/chat_page.dart';

import 'support/chat_driver.dart';
import 'support/e2e_sandbox.dart';
import 'support/fake_backend.dart';

const _kGreeting = 'Still here.';
const _kHeadClock = '2020-01-04T19:00:00.000Z';
const _kHeadStart = '2020-01-01';

Uint8List _livedInFpchat(CharacterCard card) {
  final root = <String, dynamic>{
    'format': kFpchatFormatId,
    'version': kFpchatFormatVersion,
    'messages': [
      {'name': 'User', 'is_user': true, 'mes': 'hey'},
      {'name': 'Misty', 'is_user': false, 'mes': _kGreeting},
    ],
    'fpai': {
      'version': 1,
      'kind': 'timeline',
      'stamp_version': kFpchatStampVersion,
      'character': {'name': card.name, 'stable_group_id': card.stableGroupId},
      'session': {
        'realism_enabled': true,
        'needs_sim_enabled': false,
        'time_of_day': 'evening',
        'day_count': 4,
        'story_clock': _kHeadClock,
        'story_start_date': _kHeadStart,
        'trust_level': 11,
        'affection_score': 42,
        'summary': '',
        'summary_last_index': 2,
      },
      'messages_extra': [
        {
          'i': 1,
          'swipes': [_kGreeting],
          'swipe_index': 0,
          'swipe_durations': [0],
          'metadata': {
            'realism_state': {
              'trustLevel': 11,
              'affectionScore': 42,
              'timeOfDay': 'evening',
              'dayCount': 4,
              'storyClock': _kHeadClock,
              'storyStartDate': _kHeadStart,
            },
          },
        },
      ],
    },
  };
  return encodeFpchatZip(chatJson: root);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lived-in fpchat import keeps the head clock — sandboxed', (tester) async {
    try {
      final probe = await Socket.connect(
        InternetAddress.loopbackIPv4,
        5001,
        timeout: const Duration(milliseconds: 500),
      );
      probe.destroy();
      fail('Something is listening on 127.0.0.1:5001 — close it before E2E.');
    } on SocketException {
      // Safe.
    }

    final sandbox = Directory.systemTemp.createTempSync('fpai_import_clock_');
    PathProviderPlatform.instance = SandboxPathProvider(sandbox.path);
    final backend = await FakeBackendServer.start(replyPieces: [_kGreeting]);
    addTearDown(() async => backend.close());

    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'import_llmerta_porch_memories': false,
      'realism_default': true,
      'backend_type': 'openRouter',
      'remote_api_url': '${backend.baseUrl}/v1',
      'remote_model_name': 'smoke-model',
    });

    isolateHostKeychain();
    app.main(const []);
    await pumpUntilFound(tester, find.byType(MainLayout));
    try {
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSize(const Size(1200, 800));
      await windowManager.setAlignment(Alignment.bottomRight);
      await windowManager.blur();
    } catch (e) {
      debugPrint('[e2e] window_manager placement skipped: $e');
    }
    await tester.pump(const Duration(seconds: 2));

    final ctx = tester.element(find.byType(MainLayout));
    final chatService = Provider.of<ChatService>(ctx, listen: false);
    final character = CharacterCard(
      name: 'Misty',
      description: 'Exists only inside the import-clock E2E.',
      firstMessage: _kGreeting,
      frontPorchExtensions: FrontPorchExtensions(realismEnabled: true, needsSimEnabled: false),
    )..dbId = 'char-import-clock';
    await Provider.of<CharacterRepository>(ctx, listen: false).addCharacter(character);
    await chatService.setActiveCharacter(character);

    // ignore: use_build_context_synchronously
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const ChatPage()));
    final d = ChatDriver(tester, chatService, backend);
    await d.waitForWidget(d.input);

    final outcome = await chatService.importChatPackage(
      _livedInFpchat(character),
      onCharacterMismatch: (_, _) async => true,
    );

    expect(outcome.fullRestore, isTrue);
    expect(chatService.timeService.dayCount, 4);
    expect(
      chatService.timeService.clock,
      DateTime.utc(2020, 1, 4, 19, 0),
      reason: 'the imported head clock must land, not the live clock',
    );
    expect(chatService.relationshipService.affectionScore, 42);
    expect(chatService.relationshipService.trustLevel, 11);
    expect(chatService.messages.any((m) => m.text == _kGreeting), isTrue);
    await d.waitForWidget(find.textContaining('Day 4'));
    expect(backend.unexpectedPaths, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await backend.close();
    try {
      sandbox.deleteSync(recursive: true);
    } on FileSystemException {
      // A straggler may still be writing; not a failure.
    }
  });
}
