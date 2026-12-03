// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/character_facade.dart';
import 'package:front_porch_ai/services/web/facade/chargen/chargen_create.dart';
import 'package:front_porch_ai/services/web/facade/chargen/chargen_jobs.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class _RewriteJob {
  _RewriteJob(this.characterId, this.field, this.gen);

  final String characterId;

  final String field;
  final CharacterGenService gen;
}

class ChargenRewrites {
  ChargenRewrites(
    this._characters,
    this._hub,
    this._create, {
    required GreetingRecipe Function(String id, CharacterCard card) recipeFor,
    required String? Function() busyReason,
  }) : _recipeFor = recipeFor,
       _busyReason = busyReason;

  final CharacterFacade _characters;
  final StreamHub? _hub;
  final ChargenCreate _create;
  final GreetingRecipe Function(String id, CharacterCard card) _recipeFor;
  final String? Function() _busyReason;

  _RewriteJob? _job;

  bool get busy => _job != null;

  String? writing(String characterId) {
    final job = _job;
    return job != null && job.characterId == characterId ? job.field : null;
  }

  Map<String, dynamic> start(String field, Map<String, dynamic> body) {
    final id = body['characterId']?.toString().trim() ?? '';
    if (id.isEmpty) return chargenRefuse(400, 'characterId is required');
    final card = _characters.cardByDbId(id);
    if (card == null) return chargenRefuse(404, 'character not found');
    if (_job != null) {
      return chargenRefuse(409, 'Something is being rewritten. Wait for it.');
    }
    final reason = _busyReason();
    if (reason != null) return chargenRefuse(409, reason);
    final svc = _create.readyService;
    if (svc == null) return chargenRefuse(400, 'the LLM backend is not ready');
    final job = _job = _RewriteJob(id, field, CharacterGenService(svc));
    unawaited(_run(job, card, body['direction']?.toString() ?? ''));
    return {'ok': true};
  }

  bool stop(String characterId) {
    final job = _job;
    if (job == null || job.characterId != characterId) return false;
    _job = null;
    job.gen.abort();
    _hub?.broadcast({'event': 'chargen_rewrite_stopped', 'characterId': characterId, 'field': job.field});
    return true;
  }

  Future<void> _run(_RewriteJob job, CharacterCard card, String dir) async {
    final throttle = ProgressThrottle();
    void progress(String text) {
      if (!throttle.ready) return;
      _hub?.broadcast({
        'event': 'chargen_rewrite_progress',
        'characterId': job.characterId,
        'field': job.field,
        'text': text,
      });
    }

    final recipe = _recipeFor(job.characterId, card);
    final ask = _create.loreAskFor(job.characterId, card);
    String? text;
    Lorebook? book;
    Object? failure;
    try {
      if (job.field == 'mesExample') {
        text = await job.gen.regenerateExampleDialogue(
          card: card,
          recipe: recipe,
          direction: dir,
          onProgress: progress,
        );
      } else {
        book = await job.gen.rewriteLorebook(
          card: card,
          recipe: recipe,
          concept: ask.concept,
          loreCategories: ask.loreCategories,
          loreDepth: ask.loreDepth,
          direction: dir,
          onProgress: progress,
        );
      }
    } catch (e) {
      failure = e;
    }
    if (!identical(_job, job)) return; // stopped: nothing is saved
    _job = null;
    if (text == null && book == null) {
      return _error(
        job,
        failure != null || job.gen.lastFailure != null
            ? 'The rewrite failed: '
                  '${chargenFailure(job.gen, failure?.toString(), '')}'
            : 'Nothing usable came back from the model, so it was left as '
                  'it was. Check that your model is running, then try again.',
      );
    }
    final live = _characters.cardByDbId(job.characterId);
    if (live == null) return _error(job, 'The character is gone.');
    if (text != null) live.mesExample = text;
    if (book != null) live.lorebook = book;
    if (!await _characters.update(job.characterId, const {})) {
      return _error(job, 'The rewrite could not be saved.');
    }
    _hub?.broadcast({
      'event': 'chargen_rewrite_done',
      'characterId': job.characterId,
      'field': job.field,
      'text': ?text,
      if (book != null) 'lorebook': lorebookRows(book),
    });
  }

  void _error(_RewriteJob job, String error) => _hub?.broadcast({
    'event': 'chargen_rewrite_error',
    'characterId': job.characterId,
    'field': job.field,
    'error': error,
  });
}

List<Map<String, dynamic>> lorebookRows(Lorebook? book) => [
  for (final e in book?.entries ?? const <LorebookEntry>[])
    {'name': e.name, 'content': e.content, 'handEdited': isHandEdited(e)},
];
