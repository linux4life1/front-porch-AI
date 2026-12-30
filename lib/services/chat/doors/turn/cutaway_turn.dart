// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

import '../../away_self_care.dart';
import '../../group_memory.dart';
import '../../presence_derive.dart';
import '../../stop_sequences.dart';
import '../../story_clock.dart';
import 'turn_engine.dart';

const cutawayKey = 'povCutaway';

/// A snapshot of an already running scene. No new clock or care ledger.
/// Only a change of activity, a quarter-hour of progress, or a new outcome
/// earns another automatic turn during the same absence.
class AwayBeat {
  const AwayBeat(this.label, this.action, this.phase);
  final String label;
  final String action;
  final String phase;

  static AwayBeat capture(PresenceWhere where, AwayCare care, DateTime clock, String hours) {
    if (where == PresenceWhere.atWork) {
      final range = parseWorkHoursRange(hours);
      final beforeMidnight = range != null && range.$1 > range.$2 && clock.hour * 60 + clock.minute < range.$2;
      if (beforeMidnight) clock = clock.subtract(const Duration(days: 1));
      return AwayBeat('At work', 'stays focused on the task at hand', 'shift-${clock.toIso8601String().split('T').first}');
    }
    final kind = care.kind;
    final last = care.recent.lastOrNull;
    final action = switch (kind) {
      'energy' => 'rests quietly',
      'hunger' => 'takes a break to eat',
      'hygiene' => 'takes a moment to wash up',
      'bladder' => 'takes a bathroom break in private',
      _ => null,
    };
    if (action != null) {
      return AwayBeat('Away', '$action (${care.elapsed} of ${AwayCare.durations[kind]} minutes)', '$kind-${care.elapsed ~/ 15}-$last');
    }
    for (final entry in AwayCare.labels.entries) {
      final duration = AwayCare.durations[entry.key]!;
      final at = last == null ? null : DateTime.tryParse(last.split(': ').first);
      if (at == null || clock.isBefore(at) || clock.difference(at).inMinutes >= 15) break;
      if (last?.endsWith(': ${entry.value} ($duration minutes).') == true) {
        return AwayBeat('Away', '${entry.value} earlier ($duration minutes)', 'done-$last');
      }
    }
    return const AwayBeat('Away', 'takes a quiet moment alone', 'away');
  }

  bool due(List<ChatMessage> messages, String id) {
    for (final row in messages.reversed) {
      final meta = row.activeMetadata;
      final beat = meta?[cutawayKey];
      if (beat is Map && row.characterId == id) {
        final old = beat['phase'];
        // The end of a recent outcome's display window isn't a new event.
        if (phase == 'away' && old is String && old.startsWith('done-')) return false;
        return old != phase;
      }
      final witnesses = meta?[kGroupAudienceMeta];
      if (witnesses is List && witnesses.contains(id)) return true;
    }
    return true;
  }

  Map<String, dynamic> get snapshot => {'label': label, 'action': action, 'phase': phase};

  static AwayBeat? read(ChatMessage row) {
    final beat = row.activeMetadata?[cutawayKey];
    if (beat case {'label': String label, 'action': String action, 'phase': String phase}) {
      return AwayBeat(label, action, phase);
    }
    return null;
  }
}

/// The actor's own memories and current activity are a roleplay scene,
/// without a live user turn, tool lookup, judge or shared reply slot.
class CutawayTurn {
  CutawayTurn(this.engine);
  final TurnEngine engine;

  Future<bool> write(CharacterCard actor, AwayBeat beat, {ChatMessage? original, bool extend = false}) async {
    final d = engine.deps;
    final s = d.session;
    final p = engine.progress;
    final id = s.characterIdFor(actor);
    final sessionId = s.currentSessionId;
    final tail = s.messages.lastOrNull;
    final revision = tail?.editRevision;
    final epoch = p.generationEpoch;
    final originalIndex = original?.swipeIndex;
    final name = actor.name;
    bool valid() =>
        !p.cancelRequested &&
        epoch == p.generationEpoch &&
        sessionId == s.currentSessionId &&
        identical(s.messages.lastOrNull, tail) &&
        tail?.editRevision == revision &&
        original?.swipeIndex == originalIndex;
    try {
      final visible = d.doors.cast().memory.speakerVisibility(actor, privateScene: true);
      if (original != null && (!identical(original, tail) || original.characterId != id || !visible.last)) {
        return false;
      }
      // A replay belongs to the original moment. Older saves have no
      // timestamp for this scene, so never substitute the current clock.
      final running = d.doors.controls().clockRunning;
      final clock = original == null
          ? (running ? d.doors.graph().time.clock : null)
          : DateTime.tryParse(original.activeMetadata?[cutawayKey]?['sceneTime']?.toString() ?? '');
      final snapshot = beat.snapshot;
      if (clock != null) snapshot['sceneTime'] = clock.toIso8601String();
      final job = beat.label == 'At work' ? d.doors.send().speakers.workFieldsFor(actor).occupation : '';
      final user = d.services.personas.persona.name;
      final foreign = {
        user,
        'User',
        for (final card in s.groupCharacters)
          if (!identical(card, actor)) card.name,
      }..remove('');
      final g = d.doors.sessions().genSettings;
      final storage = d.services.storage;
      final budget = g.resolveMaxLength(storage);
      final context = g.resolveContextSize(storage);
      // Bound all variable prose together, including a repeatedly extended
      // or edited tail. Preserve the whole original in the transcript.
      final available = (context - budget - 500).clamp(0, 12000);
      final prefix = extend ? original!.displayText : '';
      final previous = prefix.substring((prefix.length - available ~/ 2).clamp(0, prefix.length));
      if (extend && prefix.isNotEmpty && previous.isEmpty) return false;
      final cardBudget = ((available - previous.length) ~/ 2).clamp(0, 4000);
      final memories = <String>[];
      var left = (available - previous.length - cardBudget).clamp(0, 4000);
      // Never use the raw tail, even for macros or continuation. The actor can
      // remember earlier witnessed scenes without overhearing this one.
      for (var i = s.messages.length - 1; i >= 0 && left > 0 && memories.length < 10; i--) {
        final m = s.messages[i];
        if (!visible[i] || identical(m, original) || m.isStatusBanner || m.characterId == '__director__') continue;
        final line = m.toPromptHistoryLine();
        if (line.isEmpty) continue;
        if (line.length > left) break;
        memories.add(line);
        left -= line.length;
      }
      String card(String value) =>
          value.replaceAll('{{char}}', name).replaceAll('{{user}}', user).replaceAll(RegExp(r'\{\{[^{}]*\}\}'), '').trim();
      final persona = [card(actor.personality), card(actor.description)].where((p) => p.isNotEmpty).join('\n');
      final setting = beat.label == 'At work' ? 'on shift ($job)' : 'away';
      final prompt = [
        if (persona.isNotEmpty) 'Character: $name\n${persona.substring(0, persona.length.clamp(0, cardBudget))}',
        if (memories.isNotEmpty) 'Earlier memories only. Do not answer or continue that conversation.\n${memories.reversed.join("\n")}',
        'Private scene: $name is $setting, out of contact with $user. Write from there.',
        if (running && clock != null) 'Scene time: ${StoryClock.clockPhrase(clock)}. Stay in this moment.',
        'Current activity: $name ${beat.action}. Stay within the activity. Any progress is already counted. Never quote a timer, finish an ongoing activity, recover, return or advance time.',
        if (beat.phase.startsWith('energy-')) 'The rest is still in progress. Describe settling in, sensations or drifting thoughts. End still resting, without waking or feeling restored.',
        if (job.isNotEmpty) 'Stay on shift. Show the specific work in progress. No leaving, visitors or contact with the group.',
        if (previous.isNotEmpty) 'Continue the following private RP without repeating it:\n$previous',
        'Write a full in-character roleplay turn. Aim for two paragraphs totalling about ${(budget * 0.45).round()} words. Close the second paragraph on a complete thought. Show a small choice or difficulty through the character’s actions, senses and private thoughts. Let it matter to this particular character. Keep it in the moment. No scene label or summary.',
      ].join('\n\n');
      final params = GenerationParams(
        prompt: prompt,
        systemPrompt:
            'Roleplay solely as $name in a separate scene. Only $name is here. No one in the other scene can be seen, heard or addressed. Never invent actions, words or thoughts for the player or another character. Use *actions* and natural in-character prose. Keep the focus on $name alone. Avoid second person and dialogue with others, even in memories.',
        maxLength: budget,
        minLength: g.resolveMinLength(storage),
        minP: g.resolveMinP(storage),
        topP: g.resolveTopP(storage),
        topK: g.resolveTopK(storage),
        temperature: g.resolveTemperature(storage),
        repeatPenalty: g.resolveRepeatPenalty(storage),
        repPenTokens: g.resolveRepeatPenaltyTokens(storage),
        dryMultiplier: g.resolveDryMultiplier(storage),
        dynatempRange: g.resolveDynamicTempEnabled(storage) ? g.resolveDynamicTempRange(storage) : null,
        xtcThreshold: g.resolveXtcThreshold(storage),
        xtcProbability: g.resolveXtcProbability(storage),
        stopSequences: buildPrioritizedStops(
          configured: g.resolveStopSequences(storage),
          userName: user,
          characterNames: [
            for (final c in s.groupCharacters)
              if (!identical(c, actor)) c.name,
            name,
          ],
          continueSpeakerName: extend ? name : null,
        ),
        bannedPhrases: g.resolveBannedPhrases(storage),
        reasoningEnabled: !extend && g.resolveReasoningEnabled(storage),
        reasoningMaxTokens: extend ? 0 : null,
        reasoningEffort: g.resolveReasoningEffort(storage),
        stillWant: valid,
      );
      if (!valid()) return false;
      p.maxTokens = params.maxLength;
      p.generationPhase = GenerationPhase.prefilling;
      d.notify();
      final text = StringBuffer();
      await for (final part in d.services.lanes.mouthGenerateStream(params)) {
        if (!valid()) return false;
        p.generationPhase = GenerationPhase.generating;
        p.tokensGenerated++;
        text.write(part);
        p.notifyStreamListeners();
      }
      if (!valid()) return false;
      final raw = ChatMessage(text: resolveMouthSpeech(text.toString()), sender: name, isUser: false).displayText;
      final body = raw.replaceFirst(RegExp('^' + RegExp.escape(name) + r':\s*', caseSensitive: false), '').trim();
      // Hold the completed turn until it is safe to publish. A failed attempt
      // neither fabricates a scene nor consumes a turn or a second model call.
      if (body.isEmpty || _crossesScene(body, beat, foreign)) {
        d.doors.cast().guests.setStatus('The private scene could not be completed. Try Next again.', isError: true);
        return false;
      }
      final prose = extend ? '${closeOpenThink(original!.text)}\n\n$body' : '*${beat.label}* · $body';

      if (original == null) {
        final row = ChatMessage(text: prose, sender: name, isUser: false, characterId: id, metadata: {cutawayKey: snapshot});
        d.doors.cast().memory.stamp(row, speaker: actor, private: true);
        s.messages.add(row);
      } else {
        engine.bumpMemoryEpoch();
        d.doors.graph().timeline.invalidateFrom(d.doors.sessions().history.basePosition + s.messages.length - 1);
        if (extend) {
          original.text = prose;
        } else {
          original.swipes.add(prose);
          original.swipeIndex = original.swipes.length - 1;
          original.activeMetadata = {cutawayKey: snapshot};
          d.doors.cast().memory.stamp(original, speaker: actor, private: true);
          original.thinkingDurationMs = 0;
        }
      }
      await d.doors.sessions().save();
      p.tokenBroadcast.add(extend ? '\n\n$body' : prose);
      return true;
    } catch (error) {
      debugPrint('[Cutaway] $error');
      if (valid()) d.doors.cast().guests.setStatus('Could not finish the cutaway.', isError: true);
      return false;
    } finally {
      if (epoch == p.generationEpoch && sessionId == s.currentSessionId) {
        p.tokenBroadcast.add('__DONE__');
        p.sentenceBroadcast.add('__DONE__');
      }
    }
  }

  bool _crossesScene(String text, AwayBeat beat, Set<String> foreign) {
    if (RegExp(r'\b(you|your|yours|yourself)\b|\{\{user\}\}', caseSensitive: false).hasMatch(text)) return true;
    // Reject another speaker or a named subject doing something. Avoid
    // enumerating English verbs. A memory like "I miss Ada." can still pass.
    for (final other in foreign) {
      final subject = RegExp(
        r'(?:^|[^\p{L}\p{N}_])' + RegExp.escape(other) + r'(?:\s*[*]*:|[*]*\s+\p{L})',
        unicode: true,
        caseSensitive: false,
      );
      if (subject.hasMatch(text)) return true;
    }
    if (RegExp(
      r'\b(rejoin(?:s|ed)?|return(?:s|ed)? to (the )?(group|others)|back with the others|shift (ends?|ended|is over|was over)|clock(?:s|ed)? out|headed home|fully rested|completely refreshed|wakes? up|woke up|minutes? (later|pass)|hours? (later|pass))\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      return true;
    }
    if (!beat.action.contains(' of ')) return false;
    if (beat.phase.startsWith('energy-')) {
      // Distinguish waking from staying asleep, e.g. "without waking up".
      final events = text.replaceAll(RegExp(r'\b(?:without|never|not) waking\b', caseSensitive: false), '');
      if (RegExp(
        r'\b(awoke|awakened|(?:woken|waking) (?:up|from)|(?:nap|rest|sleep) (?:(?:has |had )?ended|(?:is|was) over))\b',
        caseSensitive: false,
      ).hasMatch(events)) {
        return true;
      }
    }
    return RegExp(
      r'\b(finish(?:es|ed)?|complet(?:e[ds]?|ing)|done with)\s+(?:my |the |her |his |their )?(?:meal|lunch|dinner|shower|bath|rest|nap|washing|break)\b|\b\d+ (?:of \d+ )?minutes?\b',
      caseSensitive: false,
    ).hasMatch(text);
  }
}
