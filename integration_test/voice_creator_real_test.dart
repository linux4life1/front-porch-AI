// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show OffsetLayer;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/main.dart' as app;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';
import 'package:front_porch_ai/ui/pages/create_character_page.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';
import 'package:front_porch_ai/ui/theme/themes/app_theme_id.dart';

import 'support/e2e_sandbox.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final models = Platform.environment['FPAI_VOICE_TEST_MODELS'];

  testWidgets('desktop character editor auditions a model take and assigns it only on Save', (tester) async {
    final root = await Directory.systemTemp.createTemp('fpai_voice_editor_');
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = SandboxPathProvider(root.path);
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'import_llmerta_porch_memories': false, 'dark_mode': true});
    addTearDown(() async {
      PathProviderPlatform.instance = paths;
      try {
        await root.delete(recursive: true);
      } on FileSystemException catch (error) {
        debugPrint('Could not remove the isolated voice editor library: $error');
      }
    });

    app.main(const []);
    await pumpUntilFound(tester, find.byType(MainLayout));
    final layout = tester.element(find.byType(MainLayout));
    final storage = layout.read<StorageService>();
    final tts = layout.read<TtsService>();
    final repo = layout.read<CharacterRepository>();
    final navigator = Navigator.of(layout);
    await storage.appearance.setTheme(AppThemeId.harbor);
    await for (final pack in Directory(models!).list(followLinks: false)) {
      if (!p.basename(pack.path).startsWith('zonos3-mini-') && !p.basename(pack.path).startsWith('voice-design-')) continue;
      final target = await Directory(p.join(storage.modelsDir.path, p.basename(pack.path))).create(recursive: true);
      await for (final file in Directory(pack.path).list()) {
        if (file is File) await file.copy(p.join(target.path, p.basename(file.path)));
      }
    }
    await tts.voiceCreation.refresh();
    expect(tts.voiceCreation.supported, isTrue);
    expect(tts.voiceCreation.modelStatus(VoiceDesigner.qwen)?.phase.name, 'ready');

    final character = CharacterCard(name: 'Lantern Archivist', description: 'A fictional station archivist.');
    final png = p.join(storage.charactersDir.path, 'lantern-archivist.png');
    character.imagePath = png;
    await V2CardService().saveCardAsPng(character, png, null);
    await repo.addCharacter(character);

    Future<void> capture(String name) async {
      final destination = Platform.environment['FPAI_VOICE_PROOF'];
      if (destination == null) return;
      await tester.pump(const Duration(milliseconds: 300));
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final view = tester.view;
      final screenshot = await layer.toImage(Offset.zero & view.physicalSize, pixelRatio: 1 / view.devicePixelRatio);
      final pngBytes = await screenshot.toByteData(format: ui.ImageByteFormat.png);
      await File(p.join(destination, '$name.png')).writeAsBytes(pngBytes!.buffer.asUint8List());
      screenshot.dispose();
    }

    Future<void> press(String label) async {
      final finder = find.text(label).last;
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 200));
    }

    navigator.push(MaterialPageRoute<void>(builder: (_) => EditCharacterPage(character: character)));
    await pumpUntilFound(tester, find.text('Create voice'));
    await tester.ensureVisible(find.text('Create voice'));
    await capture('desktop-editor');
    await press('Create voice');
    await pumpUntilFound(tester, find.text('Describe the voice'));
    expect(find.text('Applies when you choose Save.'), findsOneWidget);
    final generator = find.byType(DropdownButtonFormField<VoiceDesigner>);
    await tester.tap(generator);
    await tester.pumpAndSettle();
    await press('Qwen VoiceDesign');
    final description = find.widgetWithText(TextField, 'Voice description');
    const prompt = 'A warm adult woman with a gentle alto and clear, careful diction.';
    await tester.enterText(description, prompt);
    await press('Generate voice');
    await pumpUntilFound(tester, find.text('Play original sample'), timeout: const Duration(seconds: 270));
    await capture('desktop-dialog');
    await press('Play original sample');
    await pumpUntilFound(tester, find.text('Playing sample.'), timeout: const Duration(seconds: 12));
    await press('Stop');
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Play original sample')).focusNode?.hasFocus, isTrue);
    await press('Hear in dialogue');
    await pumpUntilFound(tester, find.text('Playing dialogue.'), timeout: const Duration(seconds: 45));
    await tester.enterText(description, 'An unused idea for a different take.');
    await tester.enterText(find.widgetWithText(TextField, 'Voice name'), 'Lantern Voice');
    await press('Use this voice');
    await pumpUntilFound(tester, find.text('Lantern Voice · Pending save'));

    await press('Change voice');
    await pumpUntilFound(tester, description);
    expect(tester.widget<TextField>(description).controller?.text, prompt);
    await press('Cancel');
    await pumpUntilGone(tester, description);
    await Scrollable.ensureVisible(tester.element(find.text('Lantern Voice · Pending save')), alignment: 0.36);
    await tester.pump(const Duration(milliseconds: 150));
    await capture('desktop-staged');
    await press('Preview this voice');
    await pumpUntilFound(tester, find.text('Stop preview'));
    await press('Stop preview');
    expect((await repo.getActiveCharacterCardById(character.dbId!))?.ttsVoice, isNull);
    await press('Save');
    await pumpUntilGone(tester, find.byType(EditCharacterPage));
    final reopened = await repo.getActiveCharacterCardById(character.dbId!);
    expect(reopened?.ttsVoice, startsWith('zonos-ref-'));
    expect(await File(p.join(storage.modelsDir.path, 'zonos3-voices-v1', reopened!.ttsVoice!, 'metadata.json')).exists(), isTrue);

    final latest = reopened
      ..title = 'Saved newer title'
      ..zonosAccent = (kind: ZonosAccentKind.irish, strength: 2.0);
    final avatar = await repo.addAvatar(latest.dbId!, latest.name, await File(latest.imagePath!).readAsBytes(), 'Favorite picture');
    (latest.frontPorchExtensions ??= FrontPorchExtensions()).favoriteAvatarId = avatar;
    await repo.updateCharacter(latest);
    navigator.push(MaterialPageRoute<void>(builder: (_) => EditCharacterPage(character: character)));
    await pumpUntilFound(tester, find.byType(EditCharacterPage));
    final descriptionField = find.byWidgetPredicate((widget) => widget is TextField && widget.controller?.text == character.description);
    await tester.ensureVisible(descriptionField);
    await tester.enterText(descriptionField, 'A later note from the older editor.');
    await press('Save');
    await pumpUntilGone(tester, find.byType(EditCharacterPage));
    final finalCard = await repo.getActiveCharacterCardById(character.dbId!);
    expect(finalCard?.description, 'A later note from the older editor.');
    expect(finalCard?.title, 'Saved newer title');
    expect(finalCard?.ttsVoice, latest.ttsVoice);
    expect(finalCard?.zonosAccent, latest.zonosAccent);
    final cached = repo.characters.singleWhere((card) => card.dbId == character.dbId);
    expect(cached.avatarImages?.any((image) => image.id == avatar), isTrue);

    // Open directly after typing, without switching steps or changing roles.
    navigator.push(MaterialPageRoute<void>(builder: (_) => const CreateCharacterPage()));
    await pumpUntilFound(tester, find.text('Enter character name'));
    await tester.enterText(find.widgetWithText(TextField, 'Enter character name'), 'Keeper of Maps');
    await tester.pump();
    await press('Create voice');
    await pumpUntilFound(tester, find.text('Create voice for Keeper of Maps'));
    await press('Cancel');
    await pumpUntilGone(tester, find.text('Create voice for Keeper of Maps'));
    expect(find.text('Keeper of Maps'), findsOneWidget);
  }, skip: models == null);
}
