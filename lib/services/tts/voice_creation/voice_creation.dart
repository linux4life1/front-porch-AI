// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../../database/character_voice_receipts.dart';
import '../../../database/database.dart';
import '../../../models/zonos_accent.dart';
import '../../tts_voice_info.dart';
import '../zonos_engine.dart';
import '../zonos_model_pack.dart';
import '../zonos_voice_catalog.dart';
import 'voice_creation_models.dart';
import 'voice_creation_worker.dart';

export 'voice_creation_models.dart' show VoiceDesigner;
export 'voice_creation_worker.dart' show VoiceGenerationInterrupted;

const voiceCreationScript = "I'll leave the blue lantern by the window, and we can talk when the station is quiet.";
const voiceCreationDialogue = "The rain has eased. Put the kettle on, and I'll check the platform.";
const _idleExpiry = Duration(minutes: 30);
const _maxDrafts = 8;
const _maxTakes = 2;
const _maxDraftBytes = 32 * 1024 * 1024;
const _drainBudget = Duration(milliseconds: 500);

typedef PendingVoice = ({String draft, String take, String name});

class VoiceCreation {
  VoiceCreation({
    required Directory Function() modelDirectory,
    required ZonosEngine renderer,
    required bool Function() liveSpeech,
    required void Function() onChanged,
    AppDatabase? Function()? saveDatabase,
    VoiceCreationWorker? worker,
  }) : _directory = modelDirectory,
       _renderer = renderer,
       _liveSpeech = liveSpeech,
       _onChanged = onChanged,
       _worker = worker ?? VoiceCreationWorker(),
       _saveDatabase = saveDatabase;

  final Directory Function() _directory;
  final ZonosEngine _renderer;
  final bool Function() _liveSpeech;
  final void Function() _onChanged;
  final VoiceCreationWorker _worker;
  final AppDatabase? Function()? _saveDatabase;
  final _drafts = <String, _VoiceDraft>{};
  final _discarding = <(String, String)>{};
  final _revoked = <(String, String, String?), DateTime>{};
  final _installJobs = <VoiceDesigner, Future<bool>>{};
  final _installErrors = <VoiceDesigner, String>{};
  final _random = Random.secure();
  Map<VoiceDesigner, ZonosModelPack> _packs = {};
  String? _path;
  Future<void>? _checking;
  _Operation? _active;
  _Operation? _waiting;
  bool _hasWorker = false;
  bool _supportChecked = false;
  bool _disposed = false;
  bool _generationDrainMissed = false;
  bool _auditionDrainMissed = false;

  void _revoke(String owner, String draft, String? take) {
    final now = DateTime.now();
    _revoked.removeWhere((_, expiry) => expiry.isBefore(now));
    if (_revoked.length >= 128) _revoked.remove(_revoked.keys.first);
    _revoked[(owner, draft, take)] = now.add(const Duration(minutes: 2));
  }

  bool _wasRevoked(String owner, String draft, String? take) =>
      [_revoked[(owner, draft, null)], _revoked[(owner, draft, take)]].any((expiry) => expiry?.isAfter(DateTime.now()) ?? false);

  bool get supportChecked => _supportChecked;
  bool get supported => _renderer.supportsDraftPreview && _hasWorker;
  ZonosModelStatus get rendererStatus => _renderer.modelStatus;
  ZonosModelStatus? modelStatus(VoiceDesigner provider) {
    if (_installErrors[provider] case final error?) return (phase: ZonosModelPhase.failed, progress: null, error: error);
    return _packs[provider]?.status;
  }

  bool get active => _active != null || _waiting != null;

  Future<bool> hasCommittedVoice(String id) async => await _saveDatabase?.call()?.hasCommittedCharacterVoice(id) ?? false;

  Future<bool> checkSupport() async => _renderer.supportsDraftPreview && await _worker.supported();

  Future<void> refresh() => _checking ??= _refresh().whenComplete(() => _checking = null);

  Future<void> _refresh() async {
    final root = _directory().absolute;
    if (_path != root.path) {
      await preempt();
      _drafts.clear();
      _installErrors.clear();
      _path = root.path;
      _packs = {for (final provider in VoiceDesigner.values) provider: provider.modelPack(root, _onChanged)};
    }
    _hasWorker = _renderer.supportsDraftPreview && await _worker.supported();
    _supportChecked = true;
    final pending = supported ? <Future<void>>[_renderer.checkModelPack(), for (final pack in _packs.values) pack.inspect()] : const <Future<void>>[];
    _onChanged();
    await Future.wait(pending);
  }

  Future<bool> install(VoiceDesigner provider) => _installJobs[provider] ??= _install(provider).whenComplete(() => _installJobs.remove(provider));

  Future<bool> _install(VoiceDesigner provider) async {
    await refresh();
    if (!supported) return false;
    final pack = _packs[provider]!;
    _installErrors.remove(provider);
    try {
      if (await pack.verify()) return true;
      final parent = await pack.directory.parent.create(recursive: true);
      final capacity = await _worker.capacity(parent);
      if (capacity.disk < provider.bytes) {
        throw StateError('Free ${(provider.bytes / (1 << 30)).toStringAsFixed(1)} GiB for ${provider.label}.');
      }
      return await pack.install(null);
    } on StateError catch (error) {
      if (identical(pack, _packs[provider])) _installErrors[provider] = error.message;
      _onChanged();
      return false;
    } on FileSystemException {
      if (identical(pack, _packs[provider])) _installErrors[provider] = 'Could not access the model download directory.';
      _onChanged();
      return false;
    }
  }

  bool cancelInstall(VoiceDesigner provider) => _packs[provider]?.cancelInstall() ?? false;

  bool cancelRendererInstall() => _renderer.cancelModelDownload();

  Future<bool> installRenderer() async {
    await refresh();
    return supported && await _renderer.ensureModelReady();
  }

  void _checkPath() {
    if (_disposed || _directory().absolute.path != _path) throw StateError('The voice creator’s model directory changed. Reopen the editor.');
  }

  _VoiceDraft _draft(String owner, String id, {bool create = false}) {
    _checkPath();
    _drafts.removeWhere(
      (_, draft) => !identical(draft, _active?.draft) && !identical(draft, _waiting?.draft) && draft.touched.add(_idleExpiry).isBefore(DateTime.now()),
    );
    final current = _drafts[id];
    if (current != null && current.owner == owner) {
      current.touched = DateTime.now();
      return current;
    }
    if (current != null || !create) throw StateError('This take expired or belongs to another editor.');
    if (_drafts.length >= _maxDrafts) throw StateError('Too many voice drafts are open.');
    final draft = _VoiceDraft(owner);
    _drafts[id] = draft;
    return draft;
  }

  Future<void> generate(String owner, String draftId, String takeId, VoiceDesigner provider, String description, {String? retain}) async {
    final descriptionBytes = VoiceCreationWorker.descriptionBytes(description);
    await refresh();
    if (_wasRevoked(owner, draftId, takeId)) throw const VoiceGenerationInterrupted();
    final draft = _draft(owner, draftId, create: true);
    if (draft.takes.containsKey(takeId)) return;
    if (!supported) throw StateError('Voice creation is unavailable on this host.');
    final pack = _packs[provider]!;
    if (pack.status.phase != ZonosModelPhase.ready) throw StateError('Download ${provider.label} before generating a voice.');
    await _operate(draft, takeId, audition: false, (operation, owned) async {
      if (!await operation.waitForSetup(pack.verify()) || !owned()) throw const VoiceGenerationInterrupted();
      final capacity = await operation.waitForSetup(_worker.capacity(pack.directory));
      if (capacity.memory < provider.memoryGiB * (1 << 30)) {
        throw StateError('Free at least ${provider.memoryGiB} GiB of memory for ${provider.label}.');
      }
      if (!owned()) throw const VoiceGenerationInterrupted();
      // MOSS parses the request's seed with std::stoi.
      final seed = _random.nextInt(1 << 31);
      final audio = await _worker.generate(provider, provider.modelFile(pack), descriptionBytes, seed);
      final reference = await operation.waitForSetup(parseZonosReference(audio));
      if (!owned()) throw const VoiceGenerationInterrupted();
      final replaced = draft.takes.length == _maxTakes ? draft.takes.keys.firstWhere((id) => id != retain) : null;
      final bytes = _drafts.values.fold<int>(0, (sum, item) => sum + item.memoryBytes);
      final newTake = _VoiceTake(provider, reference, seed);
      if (bytes + newTake.memoryBytes - (draft.takes[replaced]?.memoryBytes ?? 0) > _maxDraftBytes) {
        throw StateError('Close an unused voice draft before generating another take.');
      }
      if (replaced != null) draft.takes.remove(replaced);
      draft.takes[takeId] = newTake;
      draft.touched = DateTime.now();
    });
  }

  _VoiceTake _take(_VoiceDraft draft, String id) {
    final take = draft.takes[id];
    if (take == null) throw StateError('This take has expired. Generate another take.');
    return take;
  }

  Uint8List sample(String owner, String draft, String take) => _take(_draft(owner, draft), take).reference.wave.buffer.asUint8List();

  Future<Uint8List> audition(String owner, String draftId, String takeId, ZonosAccent? accent) {
    final draft = _draft(owner, draftId);
    final take = _take(draft, takeId);
    // A stopped audition can be retried for an existing take.
    _revoked.remove((owner, draftId, takeId));
    return _operate(draft, takeId, audition: true, (operation, owned) async {
      if (!await operation.waitForSetup(_renderer.isAvailable)) throw StateError('Download ZONOS3 before auditioning in dialogue.');
      final embedding = take.embedding ?? await _renderer.prepareDraftVoice(take.reference, owned);
      if (embedding == null || !owned()) throw const VoiceGenerationInterrupted();
      final wav = await _renderer.auditionDraftVoice(voiceCreationDialogue, embedding, accent, owned);
      if (!owned()) throw const VoiceGenerationInterrupted();
      take.embedding = embedding;
      return wav;
    });
  }

  Future<T> save<T>(
    String owner,
    PendingVoice chosen,
    Future<T> Function(String voice) write, {
    required bool Function(T) saved,
    required FutureOr<T> Function(CharacterVoiceReceipt) replay,
    String? expectedVoice,
    String? target,
    String? createIntent,
  }) async {
    final createFingerprint = createIntent == null ? null : sha256.convert(utf8.encode(createIntent)).toString();
    final db = _saveDatabase?.call();
    if (db == null) throw StateError('The character database is unavailable.');
    final key = _operationKey(owner, chosen.draft, chosen.take);
    final receipt = await db.characterVoiceReceipt(key, createFingerprint: createFingerprint);
    if (receipt != null) {
      await _refreshSavedVoice();
      return replay(receipt);
    }
    final editor = _editorTarget(owner, target);
    await db.checkCharacterVoiceActivation(editor, key);
    final modelPath = _directory().absolute.path;
    final draft = _drafts[chosen.draft];
    final take = draft?.owner == owner && _path == modelPath ? _draft(owner, chosen.draft).takes[chosen.take] : null;
    final embedding = take?.embedding;
    if (take != null && embedding == null) throw StateError('Hear the take in dialogue before using it.');
    late T result;
    var attempted = false;
    bool owned() =>
        !_disposed && !_discarding.contains((owner, chosen.draft)) && !_wasRevoked(owner, chosen.draft, null) && _directory().absolute.path == modelPath;
    Future<bool> writeVoice(TtsVoiceInfo id, {bool reuse = false}) async {
      if (await db.characterVoiceReceipt(key, createFingerprint: createFingerprint) != null) return true;
      final save = CharacterVoiceSave(
        db,
        key,
        id.id,
        expectedVoice: expectedVoice,
        activationTarget: editor,
        reusingCatalogVoice: reuse,
        createFingerprint: createFingerprint,
      );
      result = await save.run(() => write(id.id));
      attempted = true;
      if (await db.characterVoiceReceipt(key, createFingerprint: createFingerprint) != null) return true;
      if (saved(result)) throw StateError('The character save did not record its voice.');
      return false;
    }

    try {
      if (take != null && embedding != null) {
        await _renderer.publishDraftVoice(
          chosen.name,
          take.reference,
          embedding,
          owned,
          (
            operation: key,
            scope: _activationScope(owner, chosen.draft),
            target: editor,
            resume: (owner: _ownerKey(owner), draft: chosen.draft, take: chosen.take),
          ),
          writeVoice,
          (voice) => writeVoice(voice, reuse: true),
          {'provider': take.provider.name, 'modelRevision': voiceDesignerModelRevision, 'seed': take.seed, 'script': voiceCreationScript},
        );
      } else {
        await _renderer.retryDraftPublication(key, editor, writeVoice, owned);
      }
    } catch (error) {
      final committed = await db.characterVoiceReceipt(key, createFingerprint: createFingerprint);
      if (committed == null) rethrow;
      // A failed response after commit must never repeat the card write.
      debugPrint('[VoiceCreation] Saved card requires catalog recovery: $error');
      await _refreshSavedVoice();
      return replay(committed);
    }
    final committed = await db.characterVoiceReceipt(key, createFingerprint: createFingerprint);
    if (committed != null) {
      await _refreshSavedVoice();
      return attempted && saved(result) ? result : replay(committed);
    }
    if (!attempted) throw StateError('The voice was not saved. Try again.');
    return result;
  }

  Future<void> _refreshSavedVoice() async {
    try {
      await _renderer.refreshVoices();
      _onChanged();
    } on FileSystemException catch (error) {
      debugPrint('[VoiceCreation] The saved voice could not be activated: $error');
      throw StateError('The character was saved. Its voice could not be activated. Save again to retry.');
    }
  }

  String? operationStatus(String owner, String draft, String take) {
    final current = _drafts[draft];
    if (current == null || current.owner != owner) return null;
    if (identical(current, _waiting?.draft) && _waiting?.take == take) return 'queued';
    if (identical(current, _active?.draft) && _active?.take == take) return 'running';
    return null;
  }

  Future<void> cancel(String owner, String draft, String take) async {
    _revoke(owner, draft, take);
    final current = _drafts[draft];
    if (current == null || current.owner != owner) return;
    await _stopDraft(current, take);
  }

  Future<void> discard(String owner, String draft, {bool confirmRelease = false, String? selectedTake}) async {
    final identity = (owner, draft);
    if (!_discarding.add(identity)) {
      if (confirmRelease) throw StateError('Wait for the pending voice to clear.');
      return;
    }
    try {
      await _abandonActivation(owner, draft, confirmRelease: confirmRelease);
      // An explicit Clear also releases the matching lease when the model
      // directory has moved. A stale copy of the catalog cannot claim it again.
      if (confirmRelease && selectedTake != null) {
        await _saveDatabase?.call()?.releaseCharacterVoiceActivation(_operationKey(owner, draft, selectedTake));
      }
      _revoke(owner, draft, null);
      final current = _drafts[draft];
      if (current != null && current.owner == owner) {
        _drafts.remove(draft);
        await _stopDraft(current, null);
      }
    } finally {
      _discarding.remove(identity);
    }
  }

  Future<PendingVoice?> pendingSave(String owner, String? target) async {
    final editor = _editorTarget(owner, target);
    final pending = await _saveDatabase?.call()?.pendingCharacterVoiceOperation(editor);
    return pending == null ? null : _renderer.pendingDraftVoice(_ownerKey(owner), editor, pending);
  }

  Future<bool> isFirstSaveAwaitingActivation(String owner, PendingVoice voice) async =>
      await _saveDatabase?.call()?.pendingCharacterVoiceOperation(_editorTarget(owner, null)) == _operationKey(owner, voice.draft, voice.take);

  String _editorTarget(String owner, String? target) => target ?? 'create:${_ownerKey(owner)}';

  String _operationKey(String owner, String draft, String take) => sha256.convert(utf8.encode(jsonEncode([owner, draft, take]))).toString();

  String _ownerKey(String owner) => sha256.convert(utf8.encode(owner)).toString();

  String _activationScope(String owner, String draft) => sha256.convert(utf8.encode(jsonEncode([owner, draft]))).toString();

  Future<void> _abandonActivation(String owner, String draft, {required bool confirmRelease}) async {
    try {
      await _renderer.abandonDraftPublication(_activationScope(owner, draft));
    } on FileSystemException catch (error) {
      debugPrint('[VoiceCreation] Abandoned voice cleanup deferred: $error');
      if (confirmRelease) throw StateError('The pending voice could not be cleared. Try again.');
    }
  }

  Future<void> _stopDraft(_VoiceDraft draft, String? take) async {
    final waiting = _waiting;
    if (waiting != null && identical(waiting.draft, draft) && (take == null || waiting.take == take)) waiting.cancel();
    final active = _active;
    if (active == null || !identical(active.draft, draft) || (take != null && active.take != take)) return;
    await _drain(active);
  }

  Future<T> _operate<T>(_VoiceDraft draft, String take, Future<T> Function(_Operation, bool Function()) run, {required bool audition}) async {
    if (_waiting != null) throw StateError('Another voice request is waiting. Try again shortly.');
    if (_liveSpeech()) throw StateError('Wait for current speech to finish before creating a voice.');
    final operation = _Operation(draft, take, audition: audition);
    final previous = _active;
    if (previous != null) {
      _waiting = operation;
      _onChanged();
      try {
        await Future.any([
          previous.done.future,
          operation.interrupted.future,
        ]).timeout(const Duration(seconds: 30), onTimeout: () => throw StateError('This voice request timed out while waiting. Try again.'));
      } finally {
        _waiting = null;
      }
      if (operation.cancelled || _liveSpeech() || _disposed) throw const VoiceGenerationInterrupted();
    }
    if (audition ? _auditionDrainMissed : _generationDrainMissed) {
      throw StateError('Restart Front Porch AI before using this voice action again. The previous request did not stop promptly.');
    }
    _active = operation;
    _onChanged();
    bool owned() => !operation.cancelled && !_disposed && _path == _directory().absolute.path && !_liveSpeech();
    try {
      return await run(operation, owned);
    } finally {
      _active = null;
      operation.done.complete();
      _onChanged();
    }
  }

  Future<void> preempt() async {
    _waiting?.cancel();
    final active = _active;
    if (active == null) return;
    await _drain(active);
  }

  Future<void> _drain(_Operation operation) => operation.drain ??= _drainOnce(operation);

  Future<void> _drainOnce(_Operation operation) async {
    operation.cancel();
    final settled = Future.wait<void>([if (!operation.audition) _worker.cancel(), operation.done.future]);
    await settled.timeout(
      _drainBudget,
      onTimeout: () {
        if (operation.audition) {
          _auditionDrainMissed = true;
        } else {
          _generationDrainMissed = true;
        }
        debugPrint('[Voice creation] Authoring stopped accepting requests after a missed cancellation deadline.');
        _onChanged();
        // Let active native work settle before live speech can use the runtime.
        return settled;
      },
    );
  }

  void dispose() {
    _disposed = true;
    _drafts.clear();
    unawaited(preempt());
  }
}

class _Operation {
  _Operation(this.draft, this.take, {required this.audition});
  final _VoiceDraft draft;
  final String take;
  final bool audition;
  final done = Completer<void>();
  final interrupted = Completer<void>();
  Future<void>? drain;
  bool get cancelled => interrupted.isCompleted;

  Future<T> waitForSetup<T>(Future<T> setup) => Future.any([interrupted.future.then<T>((_) => throw const VoiceGenerationInterrupted()), setup]);

  void cancel() {
    if (!cancelled) interrupted.complete();
  }
}

class _VoiceDraft {
  _VoiceDraft(this.owner);
  final String owner;
  final takes = <String, _VoiceTake>{};
  DateTime touched = DateTime.now();

  int get memoryBytes => takes.values.fold(0, (sum, take) => sum + take.memoryBytes);
}

class _VoiceTake {
  _VoiceTake(this.provider, this.reference, this.seed);
  final VoiceDesigner provider;
  final ZonosReference reference;
  final int seed;
  Uint8List? embedding;
  int get memoryBytes => reference.wave.lengthInBytes + reference.samples.lengthInBytes + (embedding?.length ?? 0);
}
