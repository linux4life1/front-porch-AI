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

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/character_facade.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class _GreetingJob {
  _GreetingJob(this.characterId, this.index, this.gen);

  final String characterId;
  final int index;
  final CharacterGenService gen;
}

class ChargenGreetings {
  ChargenGreetings(this._llm, this._characters, this._hub, {required String? Function() busyReason})
    : _busyReason = busyReason;

  final LLMProvider _llm;
  final CharacterFacade _characters;
  final StreamHub? _hub;

  final String? Function() _busyReason;

  _GreetingJob? _greetingJob;
  final Map<String, GreetingRecipe> _recipes = {};

  ({String characterId, int last})? _all;

  bool get busy => _greetingJob != null || _all != null;

  Map<String, dynamic> startGreeting(Map<String, dynamic> body, {bool add = false}) {
    final id = body['characterId']?.toString().trim() ?? '';
    if (id.isEmpty) return _refuse(400, 'characterId is required');
    final card = _characters.cardByDbId(id);
    if (card == null) return _refuse(404, 'character not found');
    final busy = _refuseBusy();
    if (busy != null) return busy;
    final alts = card.alternateGreetings.length;
    final int index;
    if (add) {
      if (alts >= kMaxAlternateGreetings) {
        return _refuse(
          400,
          'This character already has $kMaxAlternateGreetings alternate '
          'greetings, the most it can have.',
        );
      }
      index = alts + 1;
    } else {
      final raw = body['index'];
      index = raw is num ? raw.toInt() : int.tryParse('$raw') ?? -1;
      if (index < 0 || index > alts) {
        return _refuse(400, 'index must be 0 (the first message) to $alts');
      }
    }
    final svc = _llm.activeService;
    if (!svc.isReady) return _refuse(400, 'the LLM backend is not ready');
    _startJob(id, card, index, add ? '' : body['direction']?.toString() ?? '');
    return {'ok': true, 'index': index};
  }

  Map<String, dynamic>? _refuseBusy() {
    if (busy) {
      return _refuse(409, 'A greeting is already being written. Stop it or wait for it.');
    }
    final reason = _busyReason();
    return reason == null ? null : _refuse(409, reason);
  }

  void _startJob(String id, CharacterCard card, int index, String direction) {
    final job = _greetingJob = _GreetingJob(id, index, CharacterGenService(_llm.activeService));
    unawaited(_writeGreeting(job, card, direction));
  }

  Map<String, dynamic> startRewriteAll(Map<String, dynamic> body) {
    final id = body['characterId']?.toString().trim() ?? '';
    if (id.isEmpty) return _refuse(400, 'characterId is required');
    final card = _characters.cardByDbId(id);
    if (card == null) return _refuse(404, 'character not found');
    final busy = _refuseBusy();
    if (busy != null) return busy;
    if (!_llm.activeService.isReady) {
      return _refuse(400, 'the LLM backend is not ready');
    }
    final count = card.alternateGreetings.length + 1;
    _all = (characterId: id, last: count - 1);
    _startJob(id, card, 0, '');
    return {'ok': true, 'count': count};
  }

  Future<void> _advanceAll(_GreetingJob job) async {
    final all = _all;
    if (all == null || all.characterId != job.characterId) return;
    final card = _characters.cardByDbId(job.characterId);
    if (card != null && job.index < all.last) {
      return _startJob(job.characterId, card, job.index + 1, '');
    }
    _all = null;
    if (card == null) return;
    await keepProfile(job.characterId);
    _hub?.broadcast({'event': 'chargen_greetings_rewritten', 'characterId': job.characterId});
  }

  bool profileChanged(String characterId) {
    final card = _characters.cardByDbId(characterId);
    if (card == null) return false;
    final stamp = recipeFor(characterId, card).profileFingerprint;
    if (stamp.isEmpty) return false;
    return stamp != profileFingerprintOf(card.description, card.personality, name: card.name);
  }

  Future<bool> keepProfile(String characterId) async {
    final card = _characters.cardByDbId(characterId);
    if (card == null) return false;
    final fp = profileFingerprintOf(card.description, card.personality, name: card.name);
    final stamped = (readGreetingRecipe(card) ?? const GreetingRecipe()).withProfileFingerprint(fp);
    stampGreetingRecipe(card, stamped);
    final cached = _recipes[characterId];
    if (cached != null) {
      _recipes[characterId] = cached.withProfileFingerprint(fp);
    }
    return _characters.update(characterId, const {});
  }

  int? writingGreeting(String characterId) {
    final job = _greetingJob;
    return job != null && job.characterId == characterId ? job.index : null;
  }

  bool stopGreeting(String characterId) {
    final job = _greetingJob;
    if (job == null || job.characterId != characterId) return false;
    _greetingJob = null;
    if (_all?.characterId == characterId) _all = null;
    job.gen.abort();
    _hub?.broadcast({'event': 'chargen_greeting_stopped', 'characterId': job.characterId, 'index': job.index});
    return true;
  }

  Future<Map<String, dynamic>> deleteGreeting(String characterId, int index) async {
    if (busy) {
      return _refuse(409, 'Wait for the greeting being written first.');
    }
    final card = _characters.cardByDbId(characterId);
    if (card == null) return _refuse(404, 'character not found');
    final alts = card.alternateGreetings;
    if (index == 0) return _refuse(400, 'The first message cannot be deleted.');
    if (index < 1 || index > alts.length) {
      return _refuse(400, 'There is no alternate greeting $index.');
    }
    final seeds = alignGreetingSeeds(card.frontPorchExtensions?.greetingSeeds ?? const [], alts.length)
      ..removeAt(index - 1);
    final ok = await _characters.update(characterId, {
      'alternateGreetings': [...alts]..removeAt(index - 1),
      'greetingSeeds': [for (final s in seeds) s?.toFields()],
    });
    if (!ok) return _refuse(500, 'The greeting could not be deleted.');
    return {'ok': true, ..._greetingsOf(characterId)};
  }

  GreetingRecipe recipeFor(String characterId, CharacterCard card) =>
      _recipes[characterId] ?? readGreetingRecipe(card) ?? const GreetingRecipe();

  void rememberRecipe(String? characterId, GreetingRecipe? recipe) {
    if (characterId == null || recipe == null) return;
    _recipes.remove(characterId);
    _recipes[characterId] = recipe;
    while (_recipes.length > 8) {
      _recipes.remove(_recipes.keys.first);
    }
  }

  Future<void> _writeGreeting(_GreetingJob job, CharacterCard card, String direction) async {
    var sentAt = DateTime.fromMillisecondsSinceEpoch(0);
    String? text;
    Object? failure;
    try {
      text = await job.gen.regenerateGreeting(
        card: card,
        index: job.index,
        direction: direction,
        recipe: recipeFor(job.characterId, card),
        onProgress: (s) {
          final now = DateTime.now();
          if (now.difference(sentAt).inMilliseconds < 120) return;
          sentAt = now;
          _hub?.broadcast({
            'event': 'chargen_greeting_progress',
            'characterId': job.characterId,
            'index': job.index,
            'text': s,
          });
        },
      );
    } catch (e) {
      failure = e;
    }
    if (!identical(_greetingJob, job)) return; // stopped: nothing is saved
    _greetingJob = null;
    if (text == null) {
      return _greetingError(
        job,
        failure == null && job.gen.lastFailure == null
            ? 'Nothing came back from the model, so the greeting was left '
                  'as it was. Check that your model is running, then try '
                  'again.'
            : 'The greeting could not be written: '
                  '${failure ?? job.gen.lastFailure}',
      );
    }
    if (!await _saveGreeting(job.characterId, job.index, text)) {
      return _greetingError(job, 'The new greeting could not be saved.');
    }
    _hub?.broadcast({
      'event': 'chargen_greeting_done',
      'characterId': job.characterId,
      'index': job.index,
      'text': text,
      ..._greetingsOf(job.characterId),
    });
    await _advanceAll(job);
  }

  Future<bool> _saveGreeting(String id, int index, String text) async {
    final card = _characters.cardByDbId(id);
    if (card == null) return false;
    if (index == 0) return _characters.update(id, {'firstMessage': text});
    final alts = [...card.alternateGreetings];
    final seeds = alignGreetingSeeds(card.frontPorchExtensions?.greetingSeeds ?? const [], alts.length);
    if (index <= alts.length) {
      alts[index - 1] = text;
    } else {
      alts.add(text);
      seeds.add(null);
    }
    return _characters.update(id, {
      'alternateGreetings': alts,
      'greetingSeeds': [for (final s in seeds) s?.toFields()],
    });
  }

  Map<String, dynamic> _greetingsOf(String id) {
    final card = _characters.cardByDbId(id);
    return {
      'firstMessage': card?.firstMessage ?? '',
      'alternateGreetings': card?.alternateGreetings ?? const <String>[],
    };
  }

  void _greetingError(_GreetingJob job, String error) {
    if (_all?.characterId == job.characterId) _all = null;
    _hub?.broadcast({
      'event': 'chargen_greeting_error',
      'characterId': job.characterId,
      'index': job.index,
      'error': error,
    });
  }

  Map<String, dynamic> _refuse(int status, String error) => {'ok': false, 'status': status, 'error': error};
}
