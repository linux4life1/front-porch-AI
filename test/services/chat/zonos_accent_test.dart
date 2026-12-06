// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/scenario_card.dart';
import 'package:front_porch_ai/models/group_card.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/chat/group_speaker_resolution.dart';
import 'package:front_porch_ai/services/group_card_importer.dart';
import 'package:front_porch_ai/services/group_card_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/group_member_card_save.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';
import 'package:front_porch_ai/services/web/facade/chat/message_speech_ref.dart';

import '../../helpers/reprocess_needs_harness.dart' show ReprocessHarness, setupReprocessPathProviderMock;

const irish = (kind: ZonosAccentKind.irish, strength: 2.0);
const australian = (kind: ZonosAccentKind.australian, strength: 1.5);

ChatMessage line({String? speakerId, bool user = false, Map<String, dynamic>? metadata}) =>
    ChatMessage(text: 'Meet me outside.', sender: 'Alex', isUser: user, characterId: speakerId, metadata: metadata);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test('accent round trips with a V2 card; explicit Off preserves sibling metadata', () {
    final card = CharacterCard(
      name: 'Alex',
      rawExtensions: {
        'other_extension': 'keep',
        zonosAccentExtension: {'version': 1, 'future': true},
      },
    )..zonosAccent = irish;
    expect(card.zonosAccent, irish);
    expect(card.toJson()['extensions'][zonosAccentExtension]['accent'], {'id': 'irish', 'strength': 2.0});
    applyCharacterFields(card, {'zonosAccent': null}, needsSimDefault: false);
    expect(card.zonosAccent, isNull);
    expect(card.rawExtensions, {
      'other_extension': 'keep',
      zonosAccentExtension: {'version': 1, 'future': true},
    });
  });

  test('clearing the last setting writes an empty map to a private member row', () {
    final privateMember = CharacterCard(name: 'Alex', dbId: 'private-1')..zonosAccent = irish;
    privateMember.zonosAccent = null;
    final columns = groupMemberCardColumns(privateMember);
    expect(columns.id.value, 'private-1');
    expect(columns.rawExtensions.present, isTrue);
    expect(columns.rawExtensions.value, '{}');
  });

  test('omitted patches retain unknown versions and invalid patches do not edit the card', () {
    final card = CharacterCard(
      name: 'Alex',
      rawExtensions: {
        zonosAccentExtension: {
          'version': 2,
          'accent': {'id': 'irish', 'strength': 2.0},
        },
      },
    );
    expect(card.zonosAccent, isNull);
    applyCharacterFields(card, {'name': 'Avery'}, needsSimDefault: false);
    expect(card.rawExtensions![zonosAccentExtension]['version'], 2);
    for (final invalid in [
      {'id': 'irish', 'strength': 3.5},
      {'id': 'unknown', 'strength': 2},
      {'id': 'australian', 'strength': double.nan},
    ]) {
      expect(() => applyCharacterFields(card, {'name': 'Wrong name', 'zonosAccent': invalid}, needsSimDefault: false), throwsFormatException);
      expect(card.name, 'Avery');
    }
  });

  test('private group IDs win over same-named members and deleted or ambiguous speakers stay neutral', () {
    final first = CharacterCard(name: 'Alex', dbId: 'private-1')..zonosAccent = irish;
    final second = CharacterCard(name: 'Alex', dbId: 'private-2')..zonosAccent = australian;
    final cast = [first, second];
    expect(zonosSpeakerForMessage(line(speakerId: 'private-1'), groupCast: cast), same(first));
    expect(zonosSpeakerForMessage(line(speakerId: 'private-2'), groupCast: cast), same(second));
    expect(zonosSpeakerForMessage(line(speakerId: 'missing'), groupCast: [first]), isNull);
    expect(zonosSpeakerForMessage(line(), groupCast: cast), isNull);
    expect(zonosSpeakerForMessage(line(), groupCast: [first]), same(first));
    final imported = line()..isTranscriptOnly = true;
    expect(imported.activeMetadata, isNull);
    expect(imported.persistedMetadata?[kTranscriptOnlySpeakerKey], isTrue);
    expect(zonosSpeakerForMessage(ChatMessage.fromJson(imported.toJson()), groupCast: [first]), isNull);
    expect(zonosSpeakerForMessage(line(user: true, speakerId: 'private-1'), groupCast: cast), isNull);
    expect(zonosSpeakerForMessage(line(speakerId: '__director__'), groupCast: cast), isNull);
  });

  test('Scenario facilitator prose uses its card and director narration stays neutral', () {
    final host = CharacterCard(name: 'Alex', dbId: 'host')..zonosAccent = irish;
    final prose = line(speakerId: 'host', metadata: {'presentation': scenarioPresentation});
    expect(prose.isScenarioProse, isTrue);
    expect(zonosSpeakerForMessage(prose, groupCast: null, host: host), same(host));
    expect(messageSpeechRef('scenario', prose), isNotNull);
    final narration = line(speakerId: '__director__', metadata: {kDirectorNarrationMeta: true});
    expect(zonosSpeakerForMessage(narration, groupCast: [host]), isNull);
    expect(messageSpeechRef('scenario', narration), isNotNull);
  });

  test('group overrides and public projection keep raw library input private and untouched', () {
    final source = CharacterCard(
      name: 'Alex',
      rawExtensions: {
        zonosAccentExtension: {'version': 1, 'accent': encodeZonosAccent(irish), 'localPath': '/private.wav'},
      },
    );
    final inherited = groupZonosExtensions(source, 'member', {});
    final off = groupZonosExtensions(source, 'member', {'member': null});
    expect(inherited?[zonosAccentExtension]['accent'], encodeZonosAccent(irish));
    expect(off?[zonosAccentExtension].containsKey('accent'), isFalse);
    final public = publicZonosCard({
      'members': [source.toJson()],
    });
    expect(public['members'][0]['extensions'][zonosAccentExtension], {'version': 1, 'accent': encodeZonosAccent(irish)});
    expect(source.rawExtensions?[zonosAccentExtension]['localPath'], '/private.wav');
  });

  test('a portable group PNG restores the two private voices on the same dialogue line', () async {
    final temp = await Directory.systemTemp.createTemp('zonos-group-png-');
    addTearDown(() => temp.delete(recursive: true));
    final first = CharacterCard(name: 'Mara', ttsVoice: 'wyatt')..zonosAccent = irish;
    final second = CharacterCard(name: 'June', ttsVoice: 'savannah')..zonosAccent = australian;
    final card = GroupCard(name: 'Harbor shift', members: [first, second], turnOrder: 'roundRobin');
    final png = '${temp.path}/group.png';

    final codec = GroupCardService();
    await codec.saveGroupCardAsPng(card, png);
    final portable = await codec.readGroupCard(png);
    expect(portable?.rawMemberData.map((m) => m['extensions'][zonosAccentExtension]['accent']), [encodeZonosAccent(irish), encodeZonosAccent(australian)]);

    final app = ReprocessHarness();
    addTearDown(app.dispose);
    await app.boot();
    final groups = GroupChatRepository(app.storage, app.db);
    final imported = await GroupCardImporter(groups, app.storage, app.db).importCard(portable!);
    expect(imported.created, isTrue);
    expect(imported.failCount, 0);
    final group = groups.groups.singleWhere((g) => g.name == imported.groupName);
    final rows = await GroupChatRepository(app.storage, app.db).getMembersForGroup(group.id);
    final cast = rows.map((row) => row.toCharacterCard(resolvedImagePath: '')).toList();
    final byName = {for (final member in cast) member.name: member};
    final mara = zonosSpeakerForMessage(line(speakerId: byName['Mara']!.dbId), groupCast: cast);
    final june = zonosSpeakerForMessage(line(speakerId: byName['June']!.dbId), groupCast: cast);
    expect((mara?.ttsVoice, mara?.zonosAccent), ('wyatt', irish));
    expect((june?.ttsVoice, june?.zonosAccent), ('savannah', australian));
  });

  test('browser speech references distinguish same-text rows, swipes, edits and sessions', () {
    final first = ChatMessage(text: 'Meet me outside.', sender: 'Alex', isUser: false, swipes: ['Meet me outside.', 'Meet me outside.']);
    final second = line();
    final reference = messageSpeechRef('session-1', first);
    expect(reference, isNotNull);
    expect(messageSpeechRef('session-1', first), reference);
    expect(messageSpeechRef('session-1', second), isNot(reference));
    expect(messageSpeechRef('session-2', first), isNot(reference));
    expect(messageSpeechRef('session-1', line(user: true)), isNull);
    first.swipeIndex = 1;
    expect(messageSpeechRef('session-1', first), isNot(reference));
    first.swipeIndex = 0;
    first.editRevision++;
    expect(messageSpeechRef('session-1', first), isNot(reference));
  });
}
