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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'send_spine.dart';

class IdleStage {
  IdleStage(this._s);

  final SendSpine _s;

  ChatSessionState get _session => _s.session;
  StorageService get _storageService => _s.storage;
  CastDoor get castDoor => _s.cast;
  bool get _clockRunning => _s.controls.clockRunning;
  TimeService get _timeService => _s.graph.time;
  GroupChat? get _activeGroup => _session.activeGroup;
  RealismDance get _realismDance => _s.graph.dance;
  NeedsPass get _needsPass => _s.graph.needsPass;
  NeedsSimulation get _needsSimulation => _s.graph.needs;
  RelationshipService get _relationshipService => _s.graph.relationship;
  DailyWeather? get currentWeather => _s.graph.weather.currentWeather;
  Map<String, dynamic>? get _pendingRealismMetadata => _s.graph.registers.pending;
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _s.graph.registers.pending = v;
  String _getCharacterIdFromCard(CharacterCard card) => _s.characterIdFor(card);
  CharacterCard _pickPresentGroupSpeaker() => _s.speakers.pickPresentGroupSpeaker();
  bool _speakerIsSoft(CharacterCard speaker) => castDoor.roster.speakerIsSoft(speaker);

  // Check availability at the instant stage() will pick, before spending time.
  bool canStageGroupTurn(CharacterCard? preview) {
    var at = _timeService.clock;
    if (_clockRunning) {
      final count = _storageService.generationSettings.dynamicResponsePacePeriods;
      for (var i = 0; i < count; i++) {
        at = StoryClock.snapToNextPeriod(at);
      }
    }
    final manager = _session.groupManager;
    bool available(CharacterCard c) => !_s.speakers.isScenarioFacilitator(c) && !_s.speakers.groupSpeakerSkips(c, at: at);
    if (preview != null && ((manager?.hasForcedSpeaker ?? false) || (manager?.hasQueuedSpeaker ?? false))) return available(preview);
    return _session.groupCharacters.any(available);
  }

  ({CharacterCard? speaker, String cue}) stage() {
    if (_clockRunning) {
      _timeService.advanceTimePeriods(_storageService.generationSettings.dynamicResponsePacePeriods);
    }

    CharacterCard? afkSpeaker;
    if (_activeGroup != null) {
      afkSpeaker = _pickPresentGroupSpeaker();
      final sid = _getCharacterIdFromCard(afkSpeaker);
      if (sid.isNotEmpty) _realismDance.loadIntoScalars(sid);
    }

    final afkSid = afkSpeaker == null ? '' : _getCharacterIdFromCard(afkSpeaker);
    return _s.graph.groups.asSpeaker(afkSid, () {
      if (_needsPass.active && _needsSimulation.vector.isNotEmpty && (afkSpeaker == null || !_speakerIsSoft(afkSpeaker))) {
        _pendingRealismMetadata ??= {};
        _pendingRealismMetadata!['needs_pre_turn_vector'] = Map<String, int>.from(_needsSimulation.vector);
      }
      return (speaker: afkSpeaker, cue: _buildAutonomousCue(afkSpeaker));
    });
  }

  String _buildAutonomousCue(CharacterCard? speaker) {
    final who = AfkCueSpeaker.resolve(picked: speaker, host: _session.activeCharacter);
    final charName = who.name;
    final ambitions = who.ambitions;
    final ambitionStr = ambitions.isEmpty
        ? ''
        : '\n\nIf it fits naturally, part of this time may go toward '
              '$charName\'s long-term ambition: ${ambitions.first}.';
    final pace = _storageService.generationSettings.dynamicResponsePacePeriods;
    final flavorLines = AfkFlavor.directives(
      timeOfDay: _timeService.timeOfDay,
      weather: currentWeather,
      fixation: _relationshipService.activeFixation,
      snapshotIndex: castDoor.idle.consecutiveAutoResponses,
    );
    final span = AfkFlavor.spanDirective(pace);
    final flavorStr = '\n\n${[...flavorLines, if (span.isNotEmpty) span].join('\n')}';
    final timeAdvancing = _clockRunning;
    final timeStr = timeAdvancing ? '${_timeService.timeOfDay} (Day ${_timeService.dayCount})' : '';

    if (!_needsPass.active || _needsSimulation.vector.isEmpty) {
      final preamble = timeAdvancing ? '*${AfkFlavor.timePhrase(pace)} It is now $timeStr.\n\n' : '*A while has passed.\n\n';
      return '$preamble'
          'Describe a quiet snapshot from part of $charName\'s day '
          '— something they have been doing, a moment of rest, '
          'a personal routine. Reference what they have been up to '
          'naturally, so the scene feels like part of a lived-in day.'
          '$flavorStr$ambitionStr\n\n'
          'Write ONLY narrative action and internal thought — '
          'NO dialogue, do NOT address or refer to the user, '
          'do NOT have $charName notice the user. '
          'This is a solitary scene observed from outside the chat.*';
    }

    final lowNeeds = _needsSimulation.getLowNeedsForInjection(_needsSimulation.vector, enjoysLowHygieneOverride: who.enjoysLowHygiene);
    String needsStr = '';
    if (lowNeeds.isNotEmpty) {
      needsStr = lowNeeds
          .map((n) {
            final desc = switch (n.effectiveStep) {
              0 || 1 => 'urgently pressing',
              2 => 'weighing heavily',
              3 => 'noticeably felt',
              _ => 'starting to stir',
            };
            return '${n.key} is $desc';
          })
          .join(', ');
    }

    final preamble = timeAdvancing ? '*${AfkFlavor.timePhrase(pace)} It is now $timeStr.\n\n' : '*A while has passed.\n\n';
    return '$preamble'
        'While you were away, $charName has been going about their day '
        '— handling meals, rest, and personal needs as life went on.'
        '${needsStr.isNotEmpty ? "\n\n$charName\'s current state — $needsStr." : ""}\n\n'
        'Describe a quiet snapshot from $charName\'s day, touching on '
        'some of what they have been up to (a meal, bathroom, rest, bath, '
        'or similar daily routines) so the scene feels like part of a '
        'lived-in day.'
        '$flavorStr$ambitionStr\n\n'
        'IMPORTANT: Write ONLY narrative action and internal thought — '
        'NO dialogue, do NOT address or refer to the user, '
        'do NOT have $charName notice the user. '
        'This is a solitary scene observed from outside the chat.*';
  }
}
