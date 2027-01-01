// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

library;

import 'dart:convert';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/chat/group_realism_keys.dart';
import 'package:front_porch_ai/utils/utils.dart';

const String kFpchatFormatId = 'fpai_chat';

const String kFpchatExtension = 'fpchat';

const int kFpchatFormatVersion = 1;

const int kFpchatStampVersion = 2;

const _presentationKey = 'front_porch_presentation';
const _characterPresentation = 'character';

String? _transcriptPresentation(ChatMessage message) {
  if (message.isUser || message.isStatusBanner) return null;
  if (message.isBotProse) return botPresentation;
  if (message.isScenarioProse) return scenarioPresentation;
  return _characterPresentation;
}

const Set<String> kFpchatRealismStateCoreKeys = {
  'affectionScore',
  'relationshipTier',
  'longTermScore',
  'longTermTier',
  'turnsSinceLongTermCheck',
  'shortTermDeltasSummary',
  'turnsSinceDecayCheck',
  'interCharacterRelationships',
  'characterEmotion',
  'emotionIntensity',
  'emotionCause',
  'emotionHeldTurns',
  'innerLife',
  'timeOfDay',
  'dayCount',
  'startDayOfWeek',
  'storyClock',
  'storyStartDate',
  'arousalLevel',
  'heatLevel',
  'refractoryMinutesRemaining',
  'refractoryMinutesTotal',
  'refractoryOpened',
  'refractorySoft',
  'refractoryPeakMinutes',
  'refractoryTail',
  'cooldownTurnsRemaining',
  'cooldownTurnsTotal',
  'trustLevel',
  'pendingTrustRepair',
  ...GroupRealismKeys.trustRegisters,
  'activeFixation',
  'fixationLifespan',
  'spatialStance',
  'withUser',
  'pockets',
  'needs',
};

enum FpchatPayloadKind { fpaiTimeline, sillyTavernIsh, unknown }

FpchatPayloadKind detectFpchatPayload(Map<String, dynamic> root) {
  final fpai = root['fpai'];
  if (fpai is Map) {
    final v = fpai['version'];
    if (v is int && v >= 1) return FpchatPayloadKind.fpaiTimeline;
    if (v is num && v.toInt() >= 1) return FpchatPayloadKind.fpaiTimeline;
  }
  if (root['format'] == kFpchatFormatId && root['messages'] is List) {
    return FpchatPayloadKind.sillyTavernIsh;
  }
  if (root['messages'] is List) return FpchatPayloadKind.sillyTavernIsh;
  return FpchatPayloadKind.unknown;
}

Map<String, dynamic> laneAMessage(ChatMessage m) => {
  'name': m.sender,
  'is_user': m.isUser,
  'mes': m.text,
  'send_date': DateTime.now().millisecondsSinceEpoch,
  _presentationKey: ?_transcriptPresentation(m),
};

String encodeSillyTavernJsonl(List<ChatMessage> messages, {String userName = 'User', String characterName = 'Character'}) {
  final buf = StringBuffer();
  final created = DateTime.now().millisecondsSinceEpoch;
  buf.writeln(jsonEncode({'user_name': userName, 'character_name': characterName, 'create_date': created}));
  for (var i = 0; i < messages.length; i++) {
    final m = messages[i];
    final cleanMes = stripThinkTags(m.text);
    final cleanSwipes = [for (final s in m.swipes) stripThinkTags(s)];
    final line = <String, dynamic>{
      'name': m.sender,
      'is_user': m.isUser,
      'mes': cleanMes,
      'send_date': created + i,
      'extra': <String, dynamic>{_presentationKey: ?_transcriptPresentation(m)},
    };
    if (cleanSwipes.length > 1) {
      line['swipes'] = cleanSwipes;
      final idx = m.swipeIndex.clamp(0, cleanSwipes.length - 1);
      line['swipe_id'] = idx;
      line['mes'] = cleanSwipes[idx];
    }
    buf.writeln(jsonEncode(line));
  }
  return buf.toString();
}

Map<String, dynamic>? tryParseSillyTavernJsonl(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  if (!trimmed.contains('\n')) return null;

  final lines = trimmed.split(RegExp(r'\r?\n'));
  final msgs = <Map<String, dynamic>>[];
  String? userName;
  String? charName;
  var parsed = 0;

  for (final line in lines) {
    final t = line.trim();
    if (t.isEmpty) continue;
    if (!t.startsWith('{')) return null;
    Map<String, dynamic> obj;
    try {
      final d = jsonDecode(t);
      if (d is! Map) return null;
      obj = Map<String, dynamic>.from(d);
    } catch (_) {
      return null;
    }
    parsed++;
    final hasMes = obj.containsKey('mes') || obj.containsKey('message');
    final looksHeader = !hasMes && (obj.containsKey('user_name') || obj.containsKey('character_name') || obj.containsKey('chat_metadata'));
    if (looksHeader) {
      userName = obj['user_name'] as String? ?? userName;
      charName = obj['character_name'] as String? ?? charName;
      continue;
    }
    if (!hasMes) continue;
    final mes = (obj['mes'] ?? obj['message'] ?? '').toString();
    final name = (obj['name'] ?? obj['send_name'] ?? '').toString();
    final isUser = obj['is_user'] == true || obj['isUser'] == true || (obj['is_name'] == true && name.toLowerCase() == (userName ?? 'user').toLowerCase());
    final extra = obj['extra'];
    final presentation = obj[_presentationKey] ?? (extra is Map ? extra[_presentationKey] : null);
    final entry = <String, dynamic>{
      'name': name.isEmpty ? (isUser ? (userName ?? 'User') : (charName ?? 'Char')) : name,
      'is_user': isUser,
      'mes': mes,
      'send_date': ?obj['send_date'],
      if ([botPresentation, scenarioPresentation, _characterPresentation].contains(presentation)) _presentationKey: presentation,
    };
    final swipes = obj['swipes'];
    if (swipes is List && swipes.isNotEmpty) {
      entry['swipes'] = swipes.map((e) => e.toString()).toList();
      entry['swipe_id'] = (obj['swipe_id'] as num?)?.toInt() ?? 0;
    }
    msgs.add(entry);
  }
  if (parsed < 2 || msgs.isEmpty) return null;
  return {'messages': msgs};
}

Map<String, dynamic> messagesExtraEntry(int i, ChatMessage m) {
  final map = <String, dynamic>{
    'i': i,
    'swipes': List<String>.from(m.swipes),
    'swipe_index': m.swipeIndex,
    'swipe_durations': List<int>.from(m.swipeDurations),
  };
  if (m.characterId != null) map['character_id'] = m.characterId;
  if (m.isTranscriptOnly) map[kTranscriptOnlySpeakerKey] = true;
  Map<String, dynamic> portable(Map<String, dynamic> meta) => Map<String, dynamic>.from(meta)..remove(kMemoryPresentMeta)..remove(kGroupAudienceMeta)
    ..remove('povHidden')..remove('povEvent')
    ..remove('pov_away_care_before')..remove('pov_away_care_after');
  if (m.metadata != null) {
    map['metadata'] = portable(m.metadata!);
  }
  if (m.swipeMetadata.any((e) => e != null)) {
    map['swipe_metadata'] = m.swipeMetadata.map((e) => e != null ? portable(e) : null).toList();
  }
  return map;
}

List<ChatMessage> messagesFromPackage({
  required List<dynamic> laneA,
  List<dynamic>? extras,
  String? fallbackBotName,
}) {
  final byIndex = <int, Map<String, dynamic>>{};
  if (extras != null) {
    for (final e in extras) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e);
      final i = (m['i'] as num?)?.toInt();
      if (i != null) byIndex[i] = m;
    }
  }

  final fallbackSpeaker = fallbackBotName?.trim().toLowerCase();
  final out = <ChatMessage>[];
  for (var i = 0; i < laneA.length; i++) {
    final raw = laneA[i];
    if (raw is! Map) continue;
    final a = Map<String, dynamic>.from(raw);
    final extra = byIndex[i];
    final text = (a['mes'] ?? a['text'] ?? '').toString();
    final sender = (a['name'] ?? a['sender'] ?? '').toString();
    final isUser = a['is_user'] == true || a['isUser'] == true;

    if (extra != null) {
      final swipes = (extra['swipes'] as List?)?.map((e) => e.toString()).toList() ?? [text];
      final durations = (extra['swipe_durations'] as List?)?.map((e) => (e as num).toInt()).toList() ?? List<int>.filled(swipes.length, 0);
      final swipeMeta = (extra['swipe_metadata'] as List?)?.map((e) => e != null ? Map<String, dynamic>.from(e as Map) : null).toList();
      out.add(
        ChatMessage(
          text: text,
          sender: sender,
          isUser: isUser,
          characterId: extra['character_id'] as String? ?? a['character_id'] as String?,
          isTranscriptOnly: extra[kTranscriptOnlySpeakerKey] == true,
          swipes: swipes,
          swipeIndex: (extra['swipe_index'] as num?)?.toInt() ?? 0,
          swipeDurations: durations,
          metadata: extra['metadata'] != null ? Map<String, dynamic>.from(extra['metadata'] as Map) : null,
          swipeMetadata: swipeMeta,
        ),
      );
    } else {
      final presentation = a[_presentationKey];
      final botProse = !isUser &&
          (presentation == botPresentation ||
              (presentation == null &&
                  fallbackSpeaker != null &&
                  fallbackSpeaker.isNotEmpty &&
                  sender != 'System' &&
                  sender.trim().toLowerCase() == fallbackSpeaker));
      final mode = botProse ? botPresentation : !isUser && presentation == scenarioPresentation ? scenarioPresentation : null;
      final metadata = mode == null ? null : {'presentation': mode};
      final swipesRaw = a['swipes'];
      if (swipesRaw is List && swipesRaw.isNotEmpty) {
        final swipes = swipesRaw.map((e) => e.toString()).toList();
        final idx = ((a['swipe_id'] ?? a['swipe_index']) as num?)?.toInt() ?? 0;
        final safe = idx.clamp(0, swipes.length - 1);
        out.add(
          ChatMessage(text: swipes[safe], sender: sender, isUser: isUser, swipes: swipes, swipeIndex: safe, swipeDurations: List<int>.filled(swipes.length, 0), metadata: metadata),
        );
      } else {
        out.add(ChatMessage(text: text, sender: sender, isUser: isUser, metadata: metadata));
      }
    }
  }
  return out;
}

List<dynamic>? rekeyFpchatMessageOwner(List<dynamic>? extras, String? from, String? to) {
  if (extras == null || from == null || to == null || from == to) {
    return extras;
  }
  return [
    for (final row in extras)
      if (row is Map)
        <String, dynamic>{
          for (final e in row.entries) '${e.key}': e.key == 'character_id' ? (e.value == from ? to : e.value) : _rekeyCharStamps(e.value, from, to),
        }
      else
        row,
  ];
}

Object? _rekeyCharStamps(Object? node, String from, String to) {
  if (node is Map) {
    return <String, dynamic>{for (final e in node.entries) '${e.key}': e.key == 'char' && e.value == from ? to : _rekeyCharStamps(e.value, from, to)};
  }
  if (node is List) {
    return [for (final v in node) _rekeyCharStamps(v, from, to)];
  }
  return node;
}

Map<String, dynamic> decodeChatJson(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map) {
    throw FormatException('chat.json root must be an object');
  }
  return Map<String, dynamic>.from(decoded);
}
