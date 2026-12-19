// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/scenario_opening.dart';

import '../../../../models/models.dart';
import '../../../chat/cast_handoff.dart';
import '../../../chat/scenario_speech.dart';
import '../../../chat/scenario_turn.dart';
import '../../../services.dart';
import '../chat/message_speech_ref.dart';

ScenarioTurn castTurn(ChatService? chat, String ref) {
  if (chat != null) {
    for (final m in chat.messages.reversed) {
      if (m.isScenarioProse && messageSpeechRef(chat.currentSessionId, m) == ref) {
        final turn = ScenarioTurn(chat.sessionStore, m, chat.sceneGuestCards);
        if (turn.snapshot != null) return turn;
      }
    }
  }
  throw StateError('The conversation changed. Reopen Cast voices.');
}

Future<Map<String, dynamic>> castWire(ChatService? chat, TtsService tts, Map<String, dynamic> data) async {
  final ref = data['speechRef'];
  if (ref != null && ref is! String) throw const FormatException('Invalid reply.');
  final turn = ref == null ? null : castTurn(chat, ref as String);
  final voices = tts.activeVoices.map((v) => v.id).toList();
  final raw = data['cast'];
  final cast = raw == null ? turn?.cast ?? const ScenarioCast() : ScenarioCast.parse(raw);
  final picks = data.containsKey('picks')
      ? ScenarioCast.readPicks(data['picks'], cast.roles.map((r) => r.id).toSet())
      : turn?.picks ?? <String, String>{};
  if (data['action'] == 'invite' || data['action'] == 'save') {
    if (turn == null || chat == null || chat.isTurnBusy || data['baseline'] != turn.baseline) {
      throw StateError('The reply or cast changed. Reopen Cast voices.');
    }
    if (data['action'] == 'invite') {
      final role = turn.cast.roles.where((r) => r.id == data['role']).firstOrNull;
      if (role == null) throw StateError('Save the role first.');
      await inviteCastRole(chat, turn, role);
    } else {
      await turn.apply(turn.baseline, data['reset'] == true ? null : cast, picks, voices, tts: tts);
    }
    return {'saved': true};
  }
  if (turn == null) {
    final text = data['text'];
    if (text is! String || text.length > 65536) throw const FormatException('Check the opening message.');
    String field(String key) => data[key] is String ? data[key] as String : '';
    final greeting = ScenarioOpening(
      text,
      ScenarioCardSnapshot(setting: field('setting'), rules: '', description: field('description'), personality: field('personality'), examples: ''),
      field('name'),
      chat?.scenarioPlayerName ?? 'User',
    );
    final narrator = data['narrator'] is String ? data['narrator'] as String : null;
    final speech = planScenarioSpeech(
      greeting.text,
      cast,
      available: voices,
      picks: greeting.forChat(cast).opening,
      editing: true,
      narrator: castNarration(tts, cast, narrator),
      ignoreAsterisks: tts.ignoreAsterisks,
      effectiveNarrator: cast.mode == 'auto' ? tts.castNarrator(narrator) : null,
    );
    final result = speech.toJson();
    for (final line in result['dialogue'] as List) {
      line['key'] = greeting.authoredKey(line['key']);
    }
    return {...result, 'visible': greeting.text};
  }
  if (data['action'] == 'play') {
    if (turn.text != data['text']) throw StateError('The reply changed. Refresh the chat.');
    final previous = turn.cast;
    turn.rememberVoices(tts);
    if (!identical(previous, turn.cast)) await turn.store.save();
    if (!turn.current) throw StateError('The reply changed.');
    final plan = turn.plan(voices, tts: tts);
    return {...plan.toJson(), 'original': plan.parts.length == 1 && plan.parts.single.voice == turn.host?.ttsVoice};
  }
  return {
    ...turn.plan(voices, draft: cast, choices: picks, tts: tts).toJson(),
    'baseline': turn.baseline,
    'cast': {...cast.toJson(), 'opening': <String, String>{}},
    'preset': turn.snapshot!.preset.toJson(),
    'picks': picks,
    'narrator': turn.host?.ttsVoice,
  };
}
