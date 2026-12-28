// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/main.dart' as app;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';
import 'package:front_porch_ai/ui/pages/chat_page.dart';
import 'package:front_porch_ai/ui/pages/create_character_page.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';
import 'package:front_porch_ai/ui/widgets/scenario_card_type_field.dart';

import 'support/chat_driver.dart';
import 'support/creator_fields.dart';
import 'support/e2e_sandbox.dart';
import 'support/fake_backend.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Scenario authoring recovers validation and opens facilitator chat',
    (tester) async {
      final root = await Directory.systemTemp.createTemp(
        'fpai_native_scenario_',
      );
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = SandboxPathProvider(root.path);
      final backend = await FakeBackendServer.start(
        replyPieces: [
          'The station clock strikes and a signal lamp turns green.',
        ],
      );
      SharedPreferences.setMockInitialValues({
        'update_auto_check': false,
        'import_llmerta_porch_memories': false,
        'backend_type': 'openRouter',
        'remote_api_url': '${backend.baseUrl}/v1',
        'remote_model_name': 'synthetic-scenario',
        'realism_default': false,
        'passage_of_time_default': false,
        'journal_enabled': false,
      });
      addTearDown(() async {
        await backend.close();
        PathProviderPlatform.instance = paths;
        // The app isolate is still alive at teardown and can hold handles
        // inside the sandbox (Drift database, an in-flight avatar PNG write).
        // Windows refuses to delete a directory with an open handle (errno 32,
        // nightly run 47616182587 windows E2E leg) where Linux/macOS unlink it
        // happily. Retry — each attempt yields to the event loop — then report
        // and move on: a leftover temp dir on an ephemeral runner must not red
        // the suite (same contract as group_smoke_test's cleanup). No
        // Future.delayed between attempts: tearDown runs in the fake-async
        // zone, where timers never fire.
        for (var attempt = 1; attempt <= 5; attempt++) {
          try {
            await root.delete(recursive: true);
            return;
          } on FileSystemException catch (error) {
            if (attempt == 5) {
              debugPrint('[e2e] sandbox cleanup left files behind: $error');
            }
          }
        }
      });

      isolateHostKeychain();
      app.main(const []);
      await pumpUntilFound(tester, find.byType(MainLayout));
      final layout = tester.element(find.byType(MainLayout));
      final navigator = Navigator.of(layout);
      final library = layout.read<CharacterRepository>();
      final chat = layout.read<ChatService>();

      Future<void> press(Finder finder) async {
        await tester.ensureVisible(finder);
        // ensureVisible's jumpTo moves the scroll POSITION only; the sliver
        // paint offsets the tap's hit test walks are not recomputed until the
        // next frame. Tapping straight after it aims at the pre-scroll point —
        // off-screen on the small macOS/Windows E2E windows (nightly run
        // 47616182587: the director-cue chip was tapped at y=686 under a
        // 645px root, silently missed, queuedSpeaker stayed null and the
        // expect below line 246 failed). Pump one frame so the scroll lands
        // before the hit test — the same order ChatDriver.tapUntilTrue uses.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(finder);
        await tester.pump(const Duration(milliseconds: 350));
      }

      navigator.push(
        MaterialPageRoute(builder: (_) => const CreateCharacterPage()),
      );
      await pumpUntilFound(tester, find.byType(ScenarioCardTypeField));

      final type = find.byType(DropdownButton<bool>);
      await tester.ensureVisible(type);
      await pumpUntilFound(tester, type.hitTestable());
      final focus = tester.widget<DropdownButton<bool>>(type).focusNode!;
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 350));
      await press(find.text('Scenario').last);

      // macOS routes Tab and editing shortcuts through native selectors.
      // Integration tests leave Flutter's synthetic selector handler off.
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        tester.testTextInput.register();
        addTearDown(tester.testTextInput.unregister);
      }
      final next = find.text('Next: Personality');
      await press(next);
      expect(find.text('Character name is required'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Night Depot');
      await pumpUntilGone(tester, find.text('Character name is required'));
      await press(next);
      expect(find.text('Setting'), findsOneWidget);
      expect(find.text('Facilitation rules'), findsOneWidget);
      expect(find.text(defaultScenarioFacilitationRules), findsOneWidget);
      // Tab traversal must start with only the new step in the focus tree.
      await pumpUntilGone(tester, find.byType(ScenarioCardTypeField));
      await enterCreatorField(tester, 'Setting', 'A terminal station.');
      final rulesField = creatorField('Facilitation rules');
      final rulesEditor = tester.widget<EditableText>(
        find.descendant(of: rulesField, matching: find.byType(EditableText)),
      );
      for (var i = 0; i < 4 && !rulesEditor.focusNode.hasFocus; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(rulesEditor.focusNode.hasFocus, isTrue);
      final selectModifier = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(selectModifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(selectModifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(rulesEditor.controller.text, isEmpty);
      await press(find.text('Next: Dialogue'));

      const opening = 'Station lights blink. “Last train,” calls the keeper.';
      await enterCreatorField(tester, 'Opening message', opening);
      for (final name in ['Lorebook', 'Porch Life', 'Review & Create']) {
        await press(find.text('Next: $name'));
      }
      expect(find.text('Card type · Scenario'), findsOneWidget);
      await press(find.widgetWithText(ElevatedButton, 'Create Character'));
      await pumpUntilFound(tester, find.text('Done'));
      final scenario = library.characters.singleWhere(
        (card) => card.name == 'Night Depot',
      );
      expect(scenario.isScenarioCard, isTrue);
      expect(scenario.facilitationRules, isEmpty);
      await press(find.text('Done'));

      navigator.push(
        MaterialPageRoute(
          builder: (_) => EditCharacterPage(character: scenario),
        ),
      );
      await pumpUntilFound(tester, find.text('Facilitation rules'));
      final reopenedRules = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'How to run the scene...',
      );
      expect(tester.widget<TextField>(reopenedRules).controller!.text, isEmpty);
      navigator.pop();
      await pumpUntilGone(tester, find.byType(EditCharacterPage));

      await tester.runAsync(() => chat.setActiveCharacter(scenario));
      navigator.push(MaterialPageRoute(builder: (_) => const ChatPage()));
      await pumpUntilFound(
        tester,
        find.textContaining(opening, findRichText: true),
      );
      expect(chat.messages.first.isScenarioProse, isTrue);
      final driver = ChatDriver(tester, chat, backend);
      await driver.sendMessage('I wait near the timetable.');
      await driver.waitFor(
        () => !chat.messages.last.isUser && !chat.isGenerating,
        () => 'the facilitator to finish replying',
      );
      await driver.waitSendable();
      expect(chat.messages.last.isUser, isFalse);
      expect(chat.messages.last.isScenarioProse, isTrue);
      expect(chat.messages.last.sender, 'Night Depot');

      final beforeContinue = chat.messages.last.displayText;
      final messageCount = chat.messages.length;
      const worldBeat = 'The attendant smiles at you. The clock strikes twice.';
      backend.replyPieces
        ..clear()
        ..add(worldBeat);
      final continueButton = find.byTooltip('Continue generation');
      await driver.waitForWidget(continueButton);
      await press(continueButton);
      await driver.waitFor(
        () => chat.messages.last.displayText.contains(worldBeat),
        () => 'the full continuation to appear',
      );
      await driver.waitSendable();
      expect(chat.messages, hasLength(messageCount));
      expect(chat.messages.last.displayText, '$beforeContinue $worldBeat');

      const unfinished = 'Beyond the platform, the signal lamp';
      const fragment =
          'turns green, drawing your attention to the service gate.';
      const completed = '$unfinished $fragment';
      chat.editMessage(chat.messages.length - 1, unfinished);
      backend.replyPieces
        ..clear()
        ..add(fragment);
      await press(continueButton);
      await driver.waitFor(
        () => chat.messages.last.displayText == completed,
        () => 'the unfinished signal-lamp sentence to be completed',
      );
      await driver.waitSendable();
      expect(chat.messages, hasLength(messageCount));
      final requestsBeforeContinue = backend.chatRequests;
      const playerLine = 'You run down the platform and leap aboard.';
      backend.replyPieces
        ..clear()
        ..add(playerLine);
      await press(continueButton);
      await driver.waitFor(
        () =>
            backend.chatRequests == requestsBeforeContinue + 1 &&
            !chat.isGenerating,
        () => 'the first Continue response to finish',
      );
      await driver.waitSendable();
      expect(chat.messages, hasLength(messageCount));
      expect(chat.messages.last.displayText, '$completed $playerLine');
      backend.replyPieces
        ..clear()
        ..add('The station clock strikes and a signal lamp turns green.');

      final groups = layout.read<GroupChatRepository>();
      final keeper = CharacterCard(
        name: scenario.name,
        description: 'The station keeper.',
      );
      await tester.runAsync(() async {
        await library.addCharacter(keeper);
        final group = await chat.forkToGroupChat(
          [keeper],
          groups,
          groupName: 'Last Train',
        );
        expect(group, isNotNull);
      });
      await driver.waitSendable();
      final facilitator = chat.cast.first;
      final ordinary = chat.cast.last;
      final queue = find.descendant(
        of: find.byKey(ValueKey('cast-member-${facilitator.id}')),
        matching: find.byTooltip('Queue Night Depot to answer the next turn'),
      );
      await driver.waitForWidget(queue);
      await driver.revealInSidebar(queue);
      final queuePill = find.descendant(
        of: queue,
        matching: find.byKey(const ValueKey('cast-chip-queue-off')),
      );
      final queueFocus = Focus.of(tester.element(queuePill));
      queueFocus.requestFocus();
      await tester.pump();
      expect(queueFocus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(chat.queuedSpeaker?.dbId, facilitator.id);
      await driver.sendMessage('I wait by the station clock.');
      await driver.waitFor(
        () => !chat.messages.last.isUser && !chat.isGenerating,
        () => 'the queued facilitator to finish replying in the group',
      );
      await driver.waitSendable();
      expect(chat.messages.last.sender, 'Night Depot');
      expect(chat.messages.last.isScenarioProse, isTrue);

      await driver.revealInSidebar(queue);
      await press(queue);
      final stepOut = find.text('Step out to direct');
      await driver.revealInSidebar(stepOut);
      await press(stepOut);
      await driver.waitFor(() => chat.observerMode, () => 'Director mode');
      await driver.waitSendable();
      expect(chat.messages.last.characterId, ordinary.id);
      expect(chat.queuedSpeaker, isNull);
      expect(
        find.byTooltip('Queue Night Depot to answer the next turn'),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('director-cue-${facilitator.id}')),
        findsNothing,
      );
      final ordinaryCue = find.byKey(ValueKey('director-cue-${ordinary.id}'));
      await driver.revealInSidebar(ordinaryCue);
      await press(ordinaryCue);
      expect(chat.queuedSpeaker?.dbId, ordinary.id);
      expect(
        find.text('Scenario facilitators take turns in Player mode.'),
        findsOneWidget,
      );
      await tester.runAsync(chat.flushPendingSaves);
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
