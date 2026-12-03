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

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/image/image.dart';
import 'package:front_porch_ai/services/web/facade/image/image_batches_facade.dart';

export 'package:front_porch_ai/services/web/facade/image/image_desk_rules.dart';
export 'package:front_porch_ai/services/web/facade/image/phone_lora_facts.dart';

class ImageFacade {
  ImageFacade(this._image, this._storage, [this._characters, ExpressionPackBoard? packBoard])
    : _packBoard = packBoard ?? expressionPackBoard;

  final ImageGenService _image;
  final StorageService _storage;

  final CharacterRepository? _characters;
  final ExpressionPackBoard _packBoard;
  LLMService? Function()? promptLlm;

  @visibleForTesting
  ComfyUrlFinder? comfyFinder;

  late final ImageStudioPackWorkspace _ws = ImageStudioPackWorkspace(
    _image,
    _storage,
    _characters,
    _packBoard,
    () => promptLlm,
  );
  late final ImageStudioConfig _config = ImageStudioConfig(_image, _storage, _ws);
  late final ImageStudioDesk _desk = ImageStudioDesk(_image, _storage, _ws, savedImageFile);
  late final ImageComfyCatalog _catalog = ImageComfyCatalog(_image, _storage);
  late final ImageStudioReady _ready = ImageStudioReady(_image, _storage, () => comfyFinder);
  late final ImageStudioPackRules _rules = ImageStudioPackRules(_storage, _packBoard);
  late final ImageBatchesFacade _batches = ImageBatchesFacade(_image, _storage, _characters, _rules);
  ImageBatchService get batches => _image.batches;
  Future<void> prepareBatch(Map<String, dynamic> body) => _batches.prepareBatch(body);
  Future<Map<String, Object>> previewBatchPrompts(Map<String, dynamic> body) => _batches.previewBatchPrompts(body);
  Future<void> reviewBatch(String id, Map<String, dynamic> body) => _batches.reviewBatch(id, body);
  Future<void> saveBatch() => _batches.saveBatch();

  late final ImageStudioPacks _packs = ImageStudioPacks(
    _image,
    _storage,
    _characters,
    _packBoard,
    workspace: _ws,
    rules: _rules,
    desk: _desk,
  );

  Map<String, dynamic> config() => _config.config();

  Future<void> updateConfig(Map<String, dynamic> f) => _config.updateConfig(f);

  Future<Map<String, dynamic>?> generate(Map<String, dynamic> f) async {
    final prompt = f['prompt']?.toString().trim() ?? '';
    if (prompt.isEmpty) return null;
    final edit = f['mode'] == 'edit';
    final reference = await _desk.reference(f);
    if (edit && reference == null) {
      throw const DeskRefused('needs_picture', 'Pick a picture to edit.');
    }
    Future<Uint8List?> run() => withoutCity96Ask(
      () => _image.generateImage(
        prompt: prompt,
        negativePrompt: f['negativePrompt']?.toString(),
        size: f['size']?.toString(),
        referenceImage: reference,
        intent: edit ? StudioIntent.edit : StudioIntent.create,
        editStrength: (f['editStrength'] as num?)?.toDouble(),
        isPortrait: f['isPortrait'] == true,
      ),
    );
    final source = await _askedSource(f);
    final bytes = source == null ? await run() : await withImageSource(source, run);
    if (bytes == null) return null;
    final recent = await this.recent.remember(bytes, prompt: prompt, edit: edit);
    final savedPath = recent?.path ?? await _image.saveImageToDisk(bytes);
    return {
      'image': 'data:image/png;base64,${base64Encode(bytes)}',
      'savedPath': savedPath,
      'filename': savedPath != null ? p.basename(savedPath) : null,
      if (recent != null) 'recent': recent.toJson(),
    };
  }

  Future<ImageSource?> _askedSource(Map<String, dynamic> f) async {
    if (f['source'] != ImageSourceKind.creator.key) return null;
    final id = f['characterId']?.toString() ?? '';
    var name = '';
    if (id.isNotEmpty) {
      try {
        name = (await _characters?.getCharacterCardById(id))?.name ?? '';
      } catch (e) {
        debugPrint('ImageFacade: no name for creator picture $id: $e');
      }
    }
    return ImageSource(ImageSourceKind.creator, name);
  }

  late final ImageStudioRecent recent = ImageStudioRecent(_storage);

  File? chatImageFile(String name) {
    final dir = _imagesDir;
    if (dir == null) return null;
    return recent.chatCopy(name, dir) ?? savedImageFile(name);
  }

  Directory? get _imagesDir {
    final root = _storage.rootPath;
    if (root == null || root.isEmpty) return null;
    return Directory(p.join(root, 'KoboldManager', 'images'));
  }

  File? savedImageFile(String name) {
    if (name.isEmpty || name.contains('/') || name.contains(r'\') || name.contains('..')) {
      return null;
    }
    final dir = _imagesDir;
    if (dir == null) return null;
    final file = File(p.join(dir.path, name));
    if (file.existsSync()) return file;
    return recent.store.fileFor(name);
  }

  Future<Map<String, Object?>> remotePanel({required bool edit, bool refresh = false}) async {
    final cached = _image.cachedImageModels;
    final models = refresh || cached.isEmpty ? await _image.fetchImageModels() : cached;
    final settings = _storage.imageGenSettings;
    final backend = _storage.backendSettings;
    final url = resolveImageStudioRemoteAccount(
      imageRemoteApiUrl: settings.imageRemoteApiUrl,
      chatRemoteApiUrl: backend.remoteApiUrl,
      keyFor: backend.remoteApiKeyFor,
    ).url;
    final modelId = studioPrimaryFor(settings, edit: edit);
    return RemoteStudioPanel.build(
      selectedUrl: url,
      hasKey: (u) => backend.remoteApiKeyFor(u).isNotEmpty,
      signedIn: (u) => backend.bearerOverlay?.call(u) != null,
      models: models,
      listed: models.isNotEmpty && !isBundledImageCatalog(models),
      modelId: modelId,
      storedSize: settings.remoteSizeFor(modelId),
      studioSize: settings.imageGenSize,
      xaiAspect: settings.imageXaiAspect,
      xaiResolution: settings.imageXaiResolution,
    ).toJson();
  }

  Future<Map<String, dynamic>> remoteModels() async {
    final models = [...await _image.fetchImageModels()]..sort(compareImageModelsForPicker);
    return {
      'models': [
        for (final m in models)
          {
            'id': m.id,
            'name': m.displayName,
            'label': imageModelListLabel(m),
            'isPaid': m.isPaid,
            'pricingInfo': m.pricingInfo,
          },
      ],
    };
  }

  Future<Map<String, dynamic>> comfyCatalog({bool edit = false, String token = '', bool loraFacts = false}) =>
      _catalog.comfyCatalog(edit: edit, token: token, loraFacts: loraFacts);

  Future<Map<String, dynamic>> comfyWorkflowSlots(String workflowId, {bool edit = false}) =>
      _catalog.comfyWorkflowSlots(workflowId, edit: edit);

  void setExistingLoaderSupport({required String comfyUrl, required bool confirmed}) =>
      _ready.setExistingLoaderSupport(comfyUrl: comfyUrl, confirmed: confirmed);

  Future<Map<String, dynamic>> localCatalog({String model = ''}) => _ready.localCatalog(model: model);

  Future<Map<String, dynamic>> studioReady({required bool edit}) => _ready.studioReady(edit: edit);

  Future<Map<String, Object?>> installedChoice({
    required String workflowId,
    required String file,
    required bool lora,
  }) => _ready.installedChoice(workflowId: workflowId, file: file, lora: lora);

  Future<void> pickModel({required bool edit, required String file}) => _desk.pickModel(edit: edit, file: file);

  Future<void> pickGraph({required bool edit, required String id}) => _desk.pickGraph(edit: edit, id: id);

  Future<void> pickSupport({required bool edit, required String token, required String file}) =>
      _desk.pickSupport(edit: edit, token: token, file: file);

  Future<Map<String, dynamic>> saveGraphFile({
    required List<int> bytes,
    required String name,
    required bool edit,
    String? useFor,
  }) => _desk.saveGraphFile(bytes: bytes, name: name, edit: edit, useFor: useFor);

  Map<String, Object?>? packView() => _packs.packView();

  Future<Map<String, Object?>> startPack(Map<String, dynamic> f) => _packs.startPack(f);

  Map<String, Object?> cancelPack() => _packs.cancelPack();

  Future<Map<String, Object?>> importPack(Map<String, dynamic> f) => _packs.importPack(f);

  Future<Map<String, Object?>> continuePack(Map<String, dynamic> f, {bool reroll = false}) =>
      _packs.continuePack(f, reroll: reroll);

  Uint8List? packPicture(String? emotion) => _packs.packPicture(emotion);

  Map<String, Object?> packPromptDefaults() => _rules.packPromptDefaults();

  Future<Map<String, Object?>> savePackPromptDefaults(Map<String, dynamic> f) => _rules.savePackPromptDefaults(f);

  Map<String, Object?> previewPackPrompts(Map<String, dynamic> f) => _rules.previewPackPrompts(f);

  Map<String, Object?> updatePackPromptRules(Map<String, dynamic> f) => _rules.updatePackPromptRules(f);

  void requireIdlePackImport() => _ws.requireIdlePackImport();

  void requireIdleImageSettings() => _ws.requireIdleImageSettings();

  String get packConfigMode => _ws.packConfigMode;

  Future<Map<String, Object?>> packPortrait(String id) => _ws.packPortrait(id);

  Future<String> craftPackPrompt(String id, {String? instruction}) => _ws.craftPackPrompt(id, instruction: instruction);

  void discardPack() => _ws.discardPack();
}
