import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/chat_theme_overrides.dart';
import 'package:front_porch_ai/models/chat_theme_preset.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.path;
        }
        return null;
      });

  SharedPreferences.setMockInitialValues({});

  group('Database — theme_overrides column', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting();
      await db.ensureSchemaIsRepaired();
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'a session with no override reads null, set/update/clear round-trip the ' 'column, and the last themed session is inherited', () async {
        final sessionId = 'theme-null-${DateTime.now().millisecondsSinceEpoch}';
        await db.insertSession(SessionsCompanion.insert(id: sessionId));

        final result = await db.getThemeOverrides(sessionId);
        expect(result, equals(null));

        final roundTripId = 'theme-rt-${DateTime.now().millisecondsSinceEpoch}';
        await db.insertSession(SessionsCompanion.insert(id: roundTripId));

        const themeJson = '{"themeId":"ocean","fontFamily":"serif"}';
        await db.setThemeOverrides(roundTripId, themeJson);

        final roundTrip = await db.getThemeOverrides(roundTripId);
        expect(roundTrip, themeJson);

        final updateId = 'theme-upd-${DateTime.now().millisecondsSinceEpoch}';
        await db.insertSession(SessionsCompanion.insert(id: updateId));

        await db.setThemeOverrides(updateId, '{"themeId":"ocean"}');
        await db.setThemeOverrides(
          updateId, '{"themeId":"forest","userBubbleColor":"#1a1a2e"}',
        );

        final updated = await db.getThemeOverrides(updateId);
        final parsed = jsonDecode(updated!) as Map<String, dynamic>;
        expect(parsed['themeId'], 'forest');
        expect(parsed['userBubbleColor'], '#1a1a2e');

        final clearId = 'theme-clr-${DateTime.now().millisecondsSinceEpoch}';
        await db.insertSession(SessionsCompanion.insert(id: clearId));

        await db.setThemeOverrides(clearId, '{"themeId":"ocean"}');
        await db.setThemeOverrides(clearId, null);

        final cleared = await db.getThemeOverrides(clearId);
        expect(cleared, equals(null));

        final base = 'theme-last-${DateTime.now().millisecondsSinceEpoch}';
        final charId = 'char-for-last-theme';

        final oldSessionId = '$base-old';
        await db.insertSession(
          SessionsCompanion.insert(
            id: oldSessionId, characterId: Value<String?>(charId),
          ),
        );
        await db.setThemeOverrides(oldSessionId, '{"themeId":"ocean"}');

        final newSessionId = '$base-new';
        await db.insertSession(
          SessionsCompanion.insert(
            id: newSessionId, characterId: Value<String?>(charId),
          ),
        );

        final inherited = await db.getLastSessionThemeOverrides(
          characterId: charId,
        );
        expect(inherited, '{"themeId":"ocean"}');
      },
    );
  });

  group('ChatThemeOverrides — dialogue/action fields', () {
    test('toJson/fromJson, fromJsonString and copy() keep dialogueColor and '
        'actionColor, and toJson omits them when null', () {
      final overrides = ChatThemeOverrides(
        themeId: 'fantasy', dialogueColor: 'FFD54F', actionColor: 'A5D6A7',
      );
      final json = overrides.toJson();
      final restored = ChatThemeOverrides.fromJson(json);

      expect(restored.dialogueColor, 'FFD54F');
      expect(restored.actionColor, 'A5D6A7');

      final bare = ChatThemeOverrides(themeId: 'noir');
      final noirJson = bare.toJson();
      expect(noirJson.containsKey('dialogueColor'), isFalse);
      expect(noirJson.containsKey('actionColor'), isFalse);

      final galactic = ChatThemeOverrides(
        themeId: 'galactic', dialogueColor: '80DEEA', actionColor: '7C4DFF',
      );
      final copy = galactic.copy();
      expect(copy.dialogueColor, '80DEEA');
      expect(copy.actionColor, '7C4DFF');

      final cyberpunk = ChatThemeOverrides(
        themeId: 'cyberpunk', dialogueColor: '00FF41', actionColor: 'FF00FF',
      );
      final str = cyberpunk.toJsonString();
      final restoredFromString = ChatThemeOverrides.fromJsonString(str);
      expect(restoredFromString.dialogueColor, '00FF41');
      expect(restoredFromString.actionColor, 'FF00FF');
    });

    test(
      'isCustomized sees a lone dialogueColor, and every resolved colour takes ' 'the override or falls back to the preset default', () {
        final dialogueOnly = ChatThemeOverrides(
          themeId: 'fantasy', dialogueColor: 'FFD54F',
        );
        expect(dialogueOnly.isCustomized, isTrue);

        final empty = ChatThemeOverrides(themeId: 'fantasy');
        final dialoguePreset = ChatThemePreset.byId('fantasy')!;
        expect(
          empty.resolvedDialogueColor(dialoguePreset), dialoguePreset.defaultDialogueColor,
        );

        final blank = ChatThemeOverrides(themeId: 'steampunk');
        final actionPreset = ChatThemePreset.byId('steampunk')!;
        expect(
          blank.resolvedActionColor(actionPreset), actionPreset.defaultActionColor,
        );

        final explicit = ChatThemeOverrides(
          themeId: 'fantasy', dialogueColor: 'FF0000',
        );
        expect(
          explicit.resolvedDialogueColor(dialoguePreset).toARGB32(), 0xFFFF0000,
        );

        // A corrupt/foreign override string (old export, hand-edited JSON, bad web
        // payload) must not crash message-bubble build — resolve to the preset
        // default instead. Covers every color channel that parses a stored hex.
        final preset = ChatThemePreset.byId('fantasy')!;
        final bad = ChatThemeOverrides(
          themeId: 'fantasy', userBubbleColor: 'zzzzzz', userTextColor: '#rgb', aiBubbleColor: '', aiTextColor: 'not-a-color', dialogueColor: 'GGGGGG', actionColor: 'nothex', borderColor: 'oops',
        );
        expect(
          bad.resolvedUserBubbleColor(preset), preset.defaultUserBubbleColor,
        );
        expect(bad.resolvedUserTextColor(preset), preset.defaultUserTextColor);
        expect(bad.resolvedAiBubbleColor(preset), preset.defaultAiBubbleColor);
        expect(bad.resolvedAiTextColor(preset), preset.defaultAiTextColor);
        expect(bad.resolvedDialogueColor(preset), preset.defaultDialogueColor);
        expect(bad.resolvedActionColor(preset), preset.defaultActionColor);
        expect(bad.resolvedBorderColor(preset), preset.defaultBorderColor);
      },
    );

    test('every preset has dialogue and action colors', () {
      for (final preset in ChatThemePreset.presets) {
        expect(preset.defaultDialogueColor.toARGB32(), isNot(0));
        expect(preset.defaultActionColor.toARGB32(), isNot(0));
      }
    });
  });
}
