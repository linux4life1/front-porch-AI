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
import 'voice_draft_pool.dart';
import 'voice_library.dart';
import 'voice_operation.dart';
import 'voice_setup.dart';

export 'voice_creation_models.dart' show VoiceDesigner;
export 'voice_creation_worker.dart' show VoiceGenerationInterrupted;

export 'voice_library.dart' show CastCards, SavedVoice;

const voiceCreationScript = "I'll leave the blue lantern by the window, and we can talk when the station is quiet.";
const voiceCreationDialogue = "The rain has eased. Put the kettle on, and I'll check the platform.";
const _maxTakes = 2;
const _maxDraftBytes = 32 * 1024 * 1024;
const _drainBudget = Duration(milliseconds: 500);

typedef PendingVoice = ({String draft, String take, String name});

class VoiceCreation {
  VoiceCreation({
    required Directory Function() modelDirectory,
    required this._renderer,
    required this._liveSpeech,
    required this._onChanged,
    this._saveDatabase,
    this._castCards,
    VoiceCreationWorker? worker,
    VoiceDraftPool? drafts,
    ZonosModelPack Function(VoiceDesigner, Directory, void Function())? modelPack,
  }) : _directory = modelDirectory,
       _modelPack = modelPack ?? ((provider, root, changed) => provider.modelPack(root, changed)),
       _drafts = drafts ?? VoiceDraftPool(),
       _worker = worker ?? VoiceCreationWorker() {
    _instances.add(this);
  }

  static final _instances = <VoiceCreation>{};

  static Future<void> stopAll() async {
    try {
      await Future.wait(_instances.toList().map((service) => service.shutdown())).timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('[Voice creation] Shutdown interrupted: $error');
    }
  }

  final Directory Function() _directory;
  final ZonosEngine _renderer;
  final bool Function() _liveSpeech;
  final void Function() _onChanged;
  final VoiceCreationWorker _worker;
  final ZonosModelPack Function(VoiceDesigner, Directory, void Function()) _modelPack;
  final AppDatabase? Function()? _saveDatabase;
  final CastCards? _castCards;
  final VoiceDraftPool _drafts;
  final _discarding = <(String, String)>{};
  final _revoked = <(String, String, String?), DateTime>{};
  late final _models = VoiceSetup(_renderer, _worker, _directory, _modelPack, _onChanged, refresh, () => supported);
  late final _library = VoiceLibrary(_renderer, _saveDatabase, _onChanged, castCards: _castCards);
  final _random = Random.secure();
  String? _path;
  Future<void>? _checking;
  VoiceOperation? _active;
  VoiceOperation? _waiting;
  bool _hasWorker = false;
  bool _supportChecked = false;
  bool _disposed = false;
  Future<void>? _shutdown;

  void _revoke(String owner, String draft, String? take) {
    final now = DateTime.now();
    _revoked.removeWhere((_, expiry) => expiry.isBefore(now));
    if (_revoked.length >= 128) _revoked.remove(_revoked.keys.first);
    _revoked[(owner, draft, take)] = now.add(const Duration(minutes: 2));
  }

  bool _wasRevoked(String owner, String draft, String? take) =>
      [_revoked[(owner, draft, null)], _revoked[(owner, draft, take)]].any((expiry) => expiry?.isAfter(DateTime.now()) ?? false);

  bool get libraryFull => _library.libraryFull;
  int get reservedSlots => _library.reserved;
  String get fullLibraryMessage => reservedSlots > 0
      ? 'All 64 slots are full. $reservedSlots reserved for pending saves. Finish or clear a pending save, or wait up to 30 minutes.'
      : 'All 64 slots are full. Delete an unused voice to continue.';
  Future<List<SavedVoice>> library() => _library.library();
  Future<Uint8List> savedSample(String id) => _library.savedSample(id);
  Future<String?> missingVoice(String id) => _library.missingVoice(id);
  Future<void> renameVoice(String id, String name) => _library.renameVoice(id, name);
  Future<void> deleteVoice(String id) => _library.deleteVoice(id);
  Future<T> withAssignment<T>(String? id, String? original, Future<T> Function() save) => _library.withAssignment(id, original, save);
  Future<T> withAssignments<T>(Iterable<String?> selected, Future<T> Function() save) => _library.withAssignments(selected, save);

  bool get settingUp => _models.settingUp;
  VoiceDesigner? get setupProvider => _models.setupProvider;
  VoiceDesigner? get setupErrorProvider => _models.errorProvider;
  String? get setupError => _models.setupError;
  bool get rendererReady => _models.rendererReady;
  int remainingBytes(VoiceDesigner provider) => _models.remainingBytes(provider);
  Future<bool> setup(VoiceDesigner provider) => _models.setup(provider);
  void cancelSetup() => _models.cancelSetup();

  bool get supportChecked => _supportChecked;
  bool get supported => _renderer.supportsDraftPreview && _hasWorker;
  ZonosModelStatus get rendererStatus => _models.rendererStatus;
  ZonosModelStatus? modelStatus(VoiceDesigner provider) => _models.modelStatus(provider);

  bool get active => _active != null || _waiting != null;

  Future<bool> hasCommittedVoice(String id) async => await _saveDatabase?.call()?.hasCommittedCharacterVoice(id) ?? false;

  Future<bool> checkSupport() async => _renderer.supportsDraftPreview && await _worker.supported();

  Future<void> refresh() => _checking ??= _refresh().whenComplete(() => _checking = null);

  Future<void> _refresh() async {
    final root = _directory().absolute;
    if (_path != root.path) {
      await preempt();
      _drafts.clear();
      _path = root.path;
      _models.setDirectory(root);
    }
    _hasWorker = _renderer.supportsDraftPreview && await _worker.supported();
    _supportChecked = true;
    final pending = supported ? <Future<void>>[_renderer.checkModelPack(), ..._models.inspect()] : const <Future<void>>[];
    _onChanged();
    await Future.wait(pending);
    if (supported) {
      try {
        await _library.refreshCapacity();
      } on FileSystemException {
        // Report actionable access errors when the user starts a request.
      }
      _onChanged();
    }
  }

  Future<bool> install(VoiceDesigner provider) => _models.install(provider);
  bool cancelInstall(VoiceDesigner provider) => _models.cancelInstall(provider);
  Future<bool> installRenderer() => _models.installRenderer();
  bool cancelRendererInstall() => _models.cancelRendererInstall();
  void _checkPath() {
    if (_disposed || _directory().absolute.path != _path) throw StateError('The voice creator’s model directory changed. Reopen the editor.');
  }

  VoiceDraft _draft(String owner, String id, {bool create = false}) {
    _checkPath();
    return _drafts.open(owner, id, create: create, active: _active?.draft, waiting: _waiting?.draft);
  }

  Future<void> generate(String owner, String draftId, String takeId, VoiceDesigner provider, String description, {String? retain}) async {
    final descriptionBytes = VoiceCreationWorker.descriptionBytes(description);
    await refresh();
    if (_wasRevoked(owner, draftId, takeId)) throw const VoiceGenerationInterrupted();
    await _library.refreshCapacity();
    if (libraryFull) throw StateError(fullLibraryMessage);
    if (_wasRevoked(owner, draftId, takeId)) throw const VoiceGenerationInterrupted();
    final draft = _draft(owner, draftId, create: true);
    if (draft.takes.containsKey(takeId)) return;
    if (!supported) throw StateError('Voice creation is unavailable on this host.');
    final pack = _models.pack(provider);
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
      final bytes = _drafts.memoryBytes;
      final newTake = VoiceTake(provider, reference, seed);
      if (bytes + newTake.memoryBytes - (draft.takes[replaced]?.memoryBytes ?? 0) > _maxDraftBytes) {
        throw StateError('Close an unused voice draft before generating another take.');
      }
      if (replaced != null) draft.takes.remove(replaced);
      draft.takes[takeId] = newTake;
      draft.touched = DateTime.now();
    });
  }

  VoiceTake _take(VoiceDraft draft, String id) {
    final take = draft.takes[id];
    if (take == null) throw StateError('This take has expired. Generate another take.');
    return take;
  }

  Uint8List sample(String owner, String draft, String take) => _take(_draft(owner, draft), take).reference.wave.buffer.asUint8List();

  Future<Uint8List> audition(String owner, String draftId, String takeId, ZonosAccent? accent, {String? preview, String? target}) async {
    final requestId = preview ?? takeId;
    final current = _drafts[draftId];
    final take = current?.owner == owner ? current?.takes[takeId] : null;
    Uint8List? restored;
    if (take == null) {
      if (_path == null) await refresh();
      restored = await _library.recoverPreview(_ownerKey(owner), _editorTarget(owner, target), _operationKey(owner, draftId, takeId));
    }
    // Check after resolving ownership and expiry, including the disk read.
    // Stop can precede the POST or arrive during lookup. A retry gets a new ID.
    if (_wasRevoked(owner, draftId, requestId)) throw const VoiceGenerationInterrupted();
    final draft = _draft(owner, draftId, create: restored != null);
    try {
      return await _operate(draft, requestId, audition: true, (operation, owned) async {
        if (!await operation.waitForSetup(_renderer.isAvailable)) throw StateError('Download ZONOS3 before auditioning in dialogue.');
        final embedding = restored ?? take?.embedding ?? await _renderer.prepareDraftVoice(take!.reference, owned);
        if (embedding == null || !owned()) throw const VoiceGenerationInterrupted();
        final wav = await _renderer.auditionDraftVoice(voiceCreationDialogue, embedding, accent, owned);
        if (!owned()) throw const VoiceGenerationInterrupted();
        take?.embedding = embedding;
        return wav;
      });
    } finally {
      if (restored != null && draft.takes.isEmpty && identical(_drafts[draftId], draft) && _waiting?.draft != draft && _active?.draft != draft) {
        _drafts.remove(draftId);
      }
    }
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
      await _refreshSavedVoice(owner, chosen);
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
      await _refreshSavedVoice(owner, chosen);
      return replay(committed);
    }
    final committed = await db.characterVoiceReceipt(key, createFingerprint: createFingerprint);
    if (committed != null) {
      await _refreshSavedVoice(owner, chosen);
      return attempted && saved(result) ? result : replay(committed);
    }
    if (!attempted) throw StateError('This take expired. Choose Change voice and generate it again, or Undo to keep the previous voice.');
    return result;
  }

  Future<void> _refreshSavedVoice(String owner, PendingVoice chosen) async {
    // Only reached with a committed receipt. Replay no longer needs the audio.
    _drafts.committed(owner, chosen.draft, chosen.take);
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

  List<String> retainedTakes(String owner, String draft) {
    final current = _drafts[draft];
    return current != null && current.owner == owner ? current.takes.keys.toList() : const [];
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

  Future<void> _stopDraft(VoiceDraft draft, String? take) async {
    final waiting = _waiting;
    if (waiting != null && identical(waiting.draft, draft) && (take == null || waiting.take == take)) waiting.cancel();
    final active = _active;
    if (active == null || !identical(active.draft, draft) || (take != null && active.take != take)) return;
    await _drain(active);
  }

  Future<T> _operate<T>(VoiceDraft draft, String take, Future<T> Function(VoiceOperation, bool Function()) run, {required bool audition}) async {
    if (_waiting != null) throw StateError('Another voice request is waiting. Try again shortly.');
    final operation = VoiceOperation(draft, take, audition: audition);
    if (_liveSpeech()) {
      _waiting = operation;
      _onChanged();
      try {
        final elapsed = Stopwatch()..start();
        while (_liveSpeech() && !_disposed && !operation.cancelled) {
          if (elapsed.elapsed.inSeconds >= 30) throw StateError('Speech is still playing. Try again when it finishes.');
          await Future.any([operation.interrupted.future, Future<void>.delayed(const Duration(milliseconds: 100))]);
        }
        if (operation.cancelled || _disposed) throw const VoiceGenerationInterrupted();
      } finally {
        _waiting = null;
        _onChanged();
      }
    }
    final previous = _active;
    if (previous != null) {
      _waiting = operation;
      _onChanged();
      try {
        await Future.any([previous.done.future, operation.interrupted.future])
            .timeout(const Duration(seconds: 30), onTimeout: () => throw StateError('This voice request timed out while waiting. Try again.'));
      } finally {
        _waiting = null;
      }
      if (operation.cancelled || _liveSpeech() || _disposed) throw const VoiceGenerationInterrupted();
    }
    if (_disposed) throw const VoiceGenerationInterrupted();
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

  Future<void> _drain(VoiceOperation operation) => operation.drain ??= _drainOnce(operation);

  Future<void> _drainOnce(VoiceOperation operation) async {
    operation.cancel();
    final settled = Future.wait<void>([if (!operation.audition) _worker.cancel(), operation.done.future]);
    await settled.timeout(
      _drainBudget,
      onTimeout: () {
        debugPrint('[Voice creation] Waiting for stopped work to finish.');
        // Let active native work settle before live speech can use the runtime.
        return settled;
      },
    );
  }

  Future<void> shutdown() => _shutdown ??= _stop();

  Future<void> _stop() async {
    _disposed = true;
    _drafts.clear();
    try {
      await Future.wait<void>([_models.shutdown(), preempt()]);
    } finally {
      _instances.remove(this);
    }
  }

  void dispose() => unawaited(shutdown());
}
