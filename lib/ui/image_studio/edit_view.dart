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

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'studio_widgets.dart';

class EditView extends StatefulWidget {
  final Future<void> Function(Uint8List bytes, String text)? onSendToChat;

  final Future<void> Function(Uint8List bytes)? onAcceptBytes;

  final Future<void> Function(Uint8List bytes)? onSaveToGalleryBytes;

  final String acceptLabel;

  final String? initialSourcePath;
  final ValueChanged<Uint8List>? onResultImage;

  final ValueListenable<Uint8List?>? incomingPicture;

  const EditView({
    super.key,
    this.onSendToChat,
    this.onAcceptBytes,
    this.onSaveToGalleryBytes,
    this.acceptLabel = 'Use image',
    this.initialSourcePath,
    this.onResultImage,
    this.incomingPicture,
  });

  @override
  State<EditView> createState() => _EditViewState();
}

class _EditViewState extends State<EditView> {
  final TextEditingController _instructionCtrl = TextEditingController();
  Uint8List? _sourceBytes;
  Uint8List? _resultBytes;
  bool _busy = false;
  bool _saving = false;
  String _error = '';
  final _recent = StudioRecentLink();

  double _strength = kEditRecommendedStrength;

  @override
  void initState() {
    super.initState();
    _seedInitialSource();
    widget.incomingPicture?.addListener(_takeIncoming);
  }

  @override
  void dispose() {
    widget.incomingPicture?.removeListener(_takeIncoming);
    _instructionCtrl.dispose();
    _recent.dispose();
    super.dispose();
  }

  void _takeIncoming() {
    final bytes = widget.incomingPicture?.value;
    if (bytes != null && mounted) _useAsSource(bytes);
  }

  void _useAsSource(Uint8List bytes) => setState(() {
    _sourceBytes = bytes;
    _resultBytes = null;
    _error = '';
  });

  void _restoreRecent(StudioRecentEntry entry, Uint8List bytes) {
    setState(() {
      _instructionCtrl.text = entry.prompt;
      _resultBytes = bytes;
      _recent.shown = entry;
      _error = '';
    });
    widget.onResultImage?.call(bytes);
  }

  Widget get _shelf => StudioRecentShelf(
    onRestore: _restoreRecent,
    onEditPicture: _useAsSource,
    selectedName: _resultBytes == null ? null : _recent.shown?.name,
  );

  Future<void> _seedInitialSource() async {
    final path = widget.initialSourcePath;
    if (path == null || path.isEmpty) return;
    try {
      final storage = Provider.of<StorageService>(context, listen: false);
      final file = storage.resolveCharacterImage(path);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (mounted && _sourceBytes == null) {
          setState(() => _sourceBytes = bytes);
        }
      }
    } catch (_) { /* no-op */ }
  }

  Future<void> _pickSource() async {
    final result = await GuardedPicker.pickFiles(
      context,
      category: PickerPrefs.catImage,
      dialogTitle: 'Select a photo to edit',
      type: FileType.image,
    );
    final bytes = await result?.firstBytes();
    if (bytes != null && mounted) setState(() => _sourceBytes = bytes);
  }

  Future<void> _generate() async {
    if (context.read<ImageGenService>().isGenerating) return;
    final instruction = _instructionCtrl.text.trim();
    if (_sourceBytes == null || instruction.isEmpty) {
      setState(() => _error = _sourceBytes == null ? 'Add a photo to edit first.' : 'Say what should change first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
      _resultBytes = null;
    });
    final service = Provider.of<ImageGenService>(context, listen: false);
    try {
      final bytes = await service.generateImage(
        prompt: instruction,
        referenceImage: _sourceBytes,
        intent: StudioIntent.edit,
        editStrength: _strength,
      );
      if (!mounted) return;
      if (bytes != null) widget.onResultImage?.call(bytes);
      setState(() {
        _busy = false;
        _resultBytes = bytes;
        if (bytes == null) {
          _error = service.statusMessage.isNotEmpty ? service.statusMessage : 'The edit returned no image.';
        }
      });
      if (bytes != null) {
        await _recent.remember(
          context,
          bytes,
          instruction,
          edit: true,
          onChanged: () => mounted ? setState(() {}) : null,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
        });
      }
    }
  }

  void _useRecommendedEdit() {
    if (studioSettingsLocked(context)) return;
    Provider.of<StorageService>(context, listen: false).imageGenSettings.resetEditKnobsToRecommended();
    setState(() => _strength = kEditRecommendedStrength);
  }

  Future<void> _saveResult() async {
    final bytes = _resultBytes;
    if (bytes == null) return;
    setState(() => _saving = true);
    final service = Provider.of<ImageGenService>(context, listen: false);
    final path = await service.saveImageToDisk(bytes);
    if (!mounted) return;
    setState(() => _saving = false);
    if (path != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Image saved to $path'),
          backgroundColor: AppColors.resolve(context, AppColors.logReady, AppColors.lightBorder),
        ),
      );
    }
  }

  Future<void> _send() async {
    final bytes = _resultBytes;
    if (bytes == null || widget.onSendToChat == null) return;
    await widget.onSendToChat!(bytes, _instructionCtrl.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Image sent to chat')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final backendKey = context.select<StorageService, String>((s) => s.imageGenSettings.imageGenBackend);
    final model = context.select<StorageService, String>((s) => s.imageGenSettings.imageGenEditModel);
    final backend = ImageGenBackend.fromKey(backendKey);
    final cap = ImageReferenceResolver.resolveForBackend(backend: backend, modelName: model);
    final genBusy = context.select<ImageGenService, bool>((s) => s.isGenerating);

    if (_resultBytes != null && _error.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ResultView(
              imageBytes: _resultBytes!,
              hasAccept: widget.onAcceptBytes != null,
              acceptLabel: widget.acceptLabel,
              isSaving: _saving,
              onSave: _saveResult,
              onAccept: () {
                final cb = widget.onAcceptBytes;
                final bytes = _resultBytes;
                if (cb == null || bytes == null) return;
                setState(() => _saving = true);
                cb(bytes).whenComplete(() {
                  if (mounted) setState(() => _saving = false);
                });
              },
              onVariations: (_busy || genBusy) ? null : _generate,
              onEditRegen: () => setState(() {
                _resultBytes = null;
                _error = '';
              }),
              onSendToChat: widget.onSendToChat == null ? null : _send,
              source: _recent.shown,
              onSaveToGallery: widget.onSaveToGalleryBytes == null
                  ? null
                  : () {
                      final cb = widget.onSaveToGalleryBytes;
                      final bytes = _resultBytes;
                      if (cb == null || bytes == null) return;
                      setState(() => _saving = true);
                      cb(bytes).whenComplete(() {
                        if (mounted) setState(() => _saving = false);
                      });
                    },
              onKeep: _recent.shown == null ? null : () => _recent.toggleKeep(context, () => setState(() {})),
              kept: _recent.shown?.kept ?? false,
            ),
            const SizedBox(height: 16),
            _shelf,
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: StudioDeskFrame(
        promptController: _instructionCtrl,
        promptHint: 'e.g. they’re laughing, standing in a sunlit garden',
        showPack: false,
        well: kStudioEditWell,
        packNote: kStudioEditPack,
        picture: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!cap.supportsEdit)
              _degradeBanner(context, cap.degradeReason ?? 'Editing isn’t available for the current image model.'),
            EditSourceWell(
              bytes: _sourceBytes,
              busy: _busy,
              onPick: _pickSource,
              onClear: () => setState(() => _sourceBytes = null),
            ),
            if (backend != ImageGenBackend.remote) ...[const SizedBox(height: 12), _strengthSlider(context)],
            if (backend == ImageGenBackend.drawThings) ...[
              const SizedBox(height: 8),
              EditRecipeStrip(busy: _busy || genBusy, onUseRecommended: _useRecommendedEdit),
            ],
          ],
        ),
        stove: StudioEditPane(
          busy: _busy || genBusy,
          errorText: _error,
          onGenerate: (_busy || genBusy) ? null : _generate,
        ),
        below: _shelf,
      ),
    );
  }

  Widget _strengthSlider(BuildContext context) {
    final label = _strength <= 0.55
        ? 'Subtle'
        : _strength >= 0.85
        ? 'Strong'
        : 'Balanced';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'How much should change?',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary(context)),
            ),
            const Spacer(),
            Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.formAccentOf(context)),
            ),
          ],
        ),
        Slider(
          value: _strength,
          min: 0.3,
          max: 1.0,
          divisions: 14,
          label: _strength.toStringAsFixed(2),
          onChanged: _busy ? null : (v) => setState(() => _strength = v),
        ),
        Text(
          'Left keeps the reference close; right lets your instruction take '
          'over. Turn it up if a change comes out too subtle.',
          style: TextStyle(fontSize: 11.5, color: AppColors.textTertiary(context)),
        ),
      ],
    );
  }

  Widget _degradeBanner(BuildContext context, String reason) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppColors.iconSecondary(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(reason, style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSecondary(context))),
          ),
        ],
      ),
    );
  }
}
