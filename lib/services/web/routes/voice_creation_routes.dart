// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import '../../tts/voice_creation/cast_voice_save.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import '../../../database/character_voice_receipts.dart';
import '../../../models/scenario_cast.dart';
import '../../character_store/character_editor_write.dart';
import '../../tts/voice_creation/voice_creation.dart';
import '../../tts/voice_creation/voice_creation_models.dart' show voiceModelStatusJson;
import '../../tts/zonos_engine.dart';
import '../../tts/zonos_model_pack.dart';
import '../facade/character/character_card_edits.dart';
import '../middleware/auth_middleware.dart';
import '../util/util.dart';

final _uuid = RegExp(r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

String _identifier(Object? value) {
  if (value is! String || !_uuid.hasMatch(value)) throw const FormatException('Invalid voice draft or take.');
  return value;
}

String voiceCreatorOwner(shelf.Request request, String target) {
  final session = Cookies.sessionToken(request);
  final user = request.context[kAuthUserIdContextKey];
  if (user is! String || session == null) throw StateError('A signed-in owner is required.');
  return '$user:${sha256.convert(utf8.encode(session))}:$target';
}

bool voiceCreatorSameOrigin(shelf.Request request) {
  final origin = request.headers['origin'];
  final site = request.headers['sec-fetch-site'];
  return (origin == null || wsOriginAllowed(request, origin)) && (site == null || site == 'same-origin' || site == 'none');
}

bool canManageVoiceDownloads(shelf.Request request) => request.context[kAuthUserIdContextKey] == 'local';

// Verify against the same hydrated snapshot the facade will patch.
Future<void> Function(Map<String, dynamic>)? voiceEditVerifier(VoiceCreation? creator, Map<String, dynamic> body, {required bool generated}) {
  final voice = generated || body.containsKey('ttsVoice');
  if (!voice && !body.containsKey('expectedFields')) return null;
  return (existing) async {
    if (voice) await checkExpectedVoice(creator, body, existing['ttsVoice'], generated: generated);
    checkExpectedCardFields(body, existing);
  };
}

/// Compare only the fields the author edited, against the same detail
/// representation that was used to initialize the form. Lists stay atomic.
void checkExpectedCardFields(Map<String, dynamic> patch, Map<String, dynamic> current) {
  final expected = patch['expectedFields'];
  if (expected == null) return;
  if (expected is! Map) throw const FormatException('Invalid character edit baseline.');
  final realism = current['realism'];
  for (final key in expected.keys) {
    if (key == 'keepInactiveRules' || !patch.containsKey(key)) continue;
    final saved = current.containsKey(key) ? current[key] : (realism is Map ? realism[key] : null);
    if (!sameCardValue(expected[key], saved) && !sameCardValue(patch[key], saved)) {
      throw CardEditConflict(key, saved);
    }
  }
}

Future<void> checkExpectedVoice(VoiceCreation? creator, Map<String, dynamic> body, Object? current, {required bool generated}) async {
  if (!generated && !body.containsKey('expectedVoice')) {
    if (current is String && body['ttsVoice'] != current && await creator?.hasCommittedVoice(current) == true) {
      throw StateError('Reopen the editor before changing this created voice.');
    }
    return;
  }
  if ((current ?? '') != (body['expectedVoice'] ?? '')) {
    throw StateError('The saved voice changed. Reopen the editor before saving.');
  }
}

Future<T> saveWithVoiceCreation<T>(
  VoiceCreation? creator,
  shelf.Request request,
  Map<String, dynamic> body,
  String target,
  Future<T> Function() write, {
  required bool Function(T) saved,
  required FutureOr<T> Function(CharacterVoiceReceipt) replay,
}) async {
  final choice = body.remove('voiceCreation');
  final prior = body['expectedFields'];
  final recordings = ScenarioCast.read(body['voiceCast']).newRecordings(ScenarioCast.read(prior is Map ? prior['voiceCast'] : null));
  if (choice == null) {
    // Editors supply the prior choice, including '' on manual creation.
    // Imported cards and unchanged references may legitimately be missing.
    final voice = body['ttsVoice'];
    if (creator == null) return write();
    return creator.withAssignments([
      ...recordings,
      if (voice is String && body.containsKey('expectedVoice') && voice != body['expectedVoice']) voice,
    ], write);
  }
  if (!canManageVoiceDownloads(request)) throw StateError('Only the host owner can save a new voice.');
  if (creator == null || !voiceCreatorSameOrigin(request)) throw StateError('Voice creation is unavailable for this editor.');
  if (choice is! Map || choice['name'] is! String) throw const FormatException('Invalid voice selection.');
  final draft = _identifier(choice['draft']);
  final name = (choice['name'] as String).trim();
  final expected = target == 'create' ? null : (body['expectedVoice'] ?? '').toString();
  final intent = jsonEncode([name, _canonicalSaveIntent(body)]);
  try {
    return await creator.withAssignments(recordings, () => creator.save(
        voiceCreatorOwner(request, target),
        (draft: draft, take: _identifier(choice['take']), name: name),
        (id) {
          body['ttsVoice'] = id;
          return write();
        },
        saved: saved,
        replay: replay,
        expectedVoice: expected,
        target: _activationTarget(target),
        createIntent: intent,
    ));
  } on ChangedVoiceSave catch (committed) {
    if (expected == null) rethrow;
    // The previous POST committed but its response may have been lost. Reuse
    // only the recording. The *new* patch still needs all normal edit guards.
    body['ttsVoice'] = committed.voice;
    return creator.withAssignments([...recordings, if (committed.voice != expected) committed.voice], write);
  }
}

Object? _canonicalSaveIntent(Object? value) => switch (value) {
  final Map<String, dynamic> map => {for (final key in map.keys.toList()..sort()) key: _canonicalSaveIntent(map[key])},
  final List<dynamic> list => list.map(_canonicalSaveIntent).toList(),
  _ => value,
};

String? _activationTarget(String target) {
  if (target.startsWith('character:')) return target;
  if (target.startsWith('member:')) return 'member:${target.split(':').last}';
  return null;
}

class WebVoiceCreationRoutes {
  WebVoiceCreationRoutes(this._creator, Router router) {
    router.get('/api/voice/creator/status', _status);
    router.post('/api/voice/creator/library', _library);
    router.post(
      '/api/voice/creator/check',
      (shelf.Request request) => _action(request, (body) async {
        final id = body['id'];
        return _ok({'warning': id is String ? await _creator.missingVoice(id) : null, 'owner': canManageVoiceDownloads(request)});
      }, ownerOnly: false),
    );
    router.post('/api/voice/creator/install', _install);
    router.post('/api/voice/creator/cancel-install', _cancelInstall);
    router.post('/api/voice/creator/generate', _generate);
    router.post('/api/voice/creator/sample', _sample);
    router.post('/api/voice/creator/dialogue', _audition);
    router.post('/api/voice/creator/cancel', _cancel);
    router.post('/api/voice/creator/operation', _operation);
    router.post('/api/voice/creator/discard', _discard);
    router.post('/api/voice/creator/pending', _pending);
    router.post('/api/voice/creator/cast', _saveCast);
  }

  final VoiceCreation _creator;

  static const _noStore = {'Cache-Control': 'no-store'};
  shelf.Response _ok(Object? data) => JsonResponse.ok(data, extraHeaders: _noStore);

  Map<String, Object?> _models(shelf.Request r) => {
    'libraryFull': _creator.libraryFull,
    'reservedSlots': _creator.reservedSlots,
    'settingUp': _creator.settingUp,
    'setupProvider': _creator.setupProvider?.name,
    'setupErrorProvider': _creator.setupErrorProvider?.name,
    'setupError': _creator.setupError,
    'canDownload': canManageVoiceDownloads(r),
    'supported': _creator.supportChecked ? _creator.supported : null,
    'renderer': {...voiceModelStatusJson(_creator.rendererStatus), 'totalBytes': ZonosModelPack.totalBytes},
    'providers': {
      for (final provider in VoiceDesigner.values)
        if (_creator.modelStatus(provider) case final status?)
          provider.name: {...voiceModelStatusJson(status), 'totalBytes': provider.bytes, 'memoryGiB': provider.memoryGiB},
    },
  };

  Future<shelf.Response> _status(shelf.Request request) async {
    unawaited(_creator.refresh());
    return _ok(_models(request));
  }

  Future<shelf.Response> _action(shelf.Request request, FutureOr<shelf.Response> Function(Map<String, dynamic>) action, {bool ownerOnly = true}) async {
    if (ownerOnly && !canManageVoiceDownloads(request)) return JsonResponse.error(403, 'Only the host owner can create or manage voices.');
    if (!voiceCreatorSameOrigin(request)) return JsonResponse.error(403, 'Open the voice creator on this host.');
    try {
      return await action(await RequestBody.readJsonMap(request, maxBytes: 4096));
    } on FileSystemException {
      return JsonResponse.error(409, 'Could not access the voice library. Check permissions and retry.');
    } on BodyTooLarge {
      return JsonResponse.error(413, 'The voice creation request is too large.');
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    } on VoiceGenerationInterrupted {
      return JsonResponse.error(409, 'Voice generation was interrupted.');
    } on ZonosSpeechCancelled {
      return JsonResponse.error(409, 'The dialogue audition was interrupted.');
    }
  }

  String _owner(shelf.Request request, Map<String, dynamic> body) {
    final target = body['target'];
    if (target is! String || target.isEmpty || target.length > 150 || target.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw const FormatException('Invalid voice editor target.');
    }
    return voiceCreatorOwner(request, target);
  }

  VoiceDesigner _provider(Object? name) => switch (name) {
    'moss' => VoiceDesigner.moss,
    'qwen' => VoiceDesigner.qwen,
    _ => throw const FormatException('Select MOSS or Qwen VoiceDesign.'),
  };

  Future<shelf.Response> _library(shelf.Request request) => _action(request, (body) async {
    final id = body['id'];
    switch (body['action']) {
      case 'list':
        break;
      case 'sample' when id is String:
        return _wav(await _creator.savedSample(id));
      case 'rename' when id is String && body['name'] is String:
        await _creator.renameVoice(id, body['name'] as String);
      case 'delete' when id is String:
        await _creator.deleteVoice(id);
      default:
        throw const FormatException('Invalid voice library action.');
    }
    return _ok({
      'voices': [
        for (final v in await _creator.library()) {'id': v.id, 'name': v.name, 'rawName': v.rawName, 'usage': v.usage, 'locations': v.locations},
      ],
      'reservedSlots': _creator.reservedSlots,
    });
  });

  Future<shelf.Response> _install(shelf.Request request) => _action(request, (body) async {
    if (!await _creator.checkSupport()) return JsonResponse.error(503, 'Voice creation is unavailable on this host.');
    final provider = body['provider'];
    if (body['setup'] == true) {
      unawaited(_creator.setup(_provider(provider)));
    } else if (provider == 'zonos3') {
      unawaited(_creator.installRenderer());
    } else {
      unawaited(_creator.install(_provider(provider)));
    }
    return _ok(_models(request));
  });

  Future<shelf.Response> _cancelInstall(shelf.Request request) => _action(request, (body) {
    final provider = body['provider'];
    if (body['setup'] == true) {
      if (_creator.setupProvider == _provider(provider)) _creator.cancelSetup();
    } else if (provider == 'zonos3') {
      _creator.cancelRendererInstall();
    } else {
      _creator.cancelInstall(_provider(provider));
    }
    return _ok(_models(request));
  });

  Future<shelf.Response> _generate(shelf.Request request) => _action(request, (body) async {
    final description = body['description'];
    if (description is! String) throw const FormatException('Describe the voice first.');
    final owner = _owner(request, body);
    final draft = _identifier(body['draft']);
    await _creator.generate(
      owner,
      draft,
      _identifier(body['take']),
      _provider(body['provider']),
      description,
      retain: body['retain'] == null ? null : _identifier(body['retain']),
    );
    return _ok({'status': 'ready', 'takes': _creator.retainedTakes(owner, draft)});
  });

  Future<shelf.Response> _sample(shelf.Request request) =>
      _action(request, (body) => _wav(_creator.sample(_owner(request, body), _identifier(body['draft']), _identifier(body['take']))));

  Future<shelf.Response> _audition(shelf.Request request) => _action(
    request,
    (body) async => _wav(
      await _creator.audition(
        _owner(request, body),
        _identifier(body['draft']),
        _identifier(body['take']),
        validateZonosAccent(body),
        target: _activationTarget(body['target'] as String),
        preview: body['preview'] == null ? null : _identifier(body['preview']),
      ),
    ),
  );

  Future<shelf.Response> _operation(shelf.Request request) => _action(request, (body) {
    final status = _creator.operationStatus(_owner(request, body), _identifier(body['draft']), _identifier(body['take']));
    return _ok({'phase': status});
  });

  Future<shelf.Response> _cancel(shelf.Request request) => _action(request, (body) async {
    final owner = _owner(request, body);
    final draft = _identifier(body['draft']);
    await _creator.cancel(owner, draft, _identifier(body['take']));
    return _ok({'status': 'stopped', 'takes': _creator.retainedTakes(owner, draft)});
  });

  Future<shelf.Response> _saveCast(shelf.Request request) => _action(request, (body) async {
    final name = body['name'];
    if (name is! String || body['target'] != 'cast') throw const FormatException('Invalid voice selection.');
    final voice = await _creator.saveCastVoice(_owner(request, body), (draft: _identifier(body['draft']), take: _identifier(body['take']), name: name));
    return _ok({'voice': voice});
  });

  // Every editor checks for recovery on mount. Guests can still use saved
  // voices, but never read a reservation or trigger work on the host.
  Future<shelf.Response> _pending(shelf.Request request) => _action(request, (body) async {
    if (!canManageVoiceDownloads(request)) return _ok({'pending': null});
    final owner = _owner(request, body);
    final target = body['target'] as String;
    final key = _activationTarget(target);
    final pending = key == null && target != 'create' ? null : await _creator.pendingSave(owner, key);
    return _ok({
      'pending': pending == null ? null : {'target': target, 'draft': pending.draft, 'take': pending.take, 'name': pending.name},
    });
  }, ownerOnly: false);

  Future<shelf.Response> _discard(shelf.Request request) => _action(request, (body) async {
    await _creator.discard(
      _owner(request, body),
      _identifier(body['draft']),
      confirmRelease: true,
      selectedTake: body['take'] == null ? null : _identifier(body['take']),
    );
    return _ok({'status': 'discarded'});
  });

  shelf.Response _wav(Uint8List wav) => shelf.Response.ok(wav, headers: {'Content-Type': 'audio/wav', ..._noStore});
}
