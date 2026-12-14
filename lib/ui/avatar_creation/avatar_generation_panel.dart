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

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/capability/vision_support_resolver.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/image_studio/vision_gate.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/creator_palette.dart';

import 'avatar_creation_controller.dart';
import 'avatar_generation_panel/avatar_generation_panel.dart';
import 'expressions_section.dart';
import 'portrait_section.dart';

class AvatarGenerationPanel extends StatefulWidget {
  const AvatarGenerationPanel({
    super.key,
    required this.ensureCardSaved,
    required this.initialPrompt,
    this.card,
    this.existingPortraitPath,
    this.onBusyChanged,
    this.serializePortraitWrite,
  });

  final Future<CharacterCard?> Function() ensureCardSaved;

  final String initialPrompt;

  final CharacterCard? card;

  final String? existingPortraitPath;

  final ValueChanged<bool>? onBusyChanged;
  final Future<bool> Function(Future<bool> Function())? serializePortraitWrite;

  @override
  State<AvatarGenerationPanel> createState() => _AvatarGenerationPanelState();
}

class _AvatarGenerationPanelState extends State<AvatarGenerationPanel> {
  late final AvatarCreationController _c;
  bool _lastBusy = false;

  void _reportBusy() {
    if (_c.running == _lastBusy) return;
    _lastBusy = _c.running;
    widget.onBusyChanged?.call(_lastBusy);
  }

  @override
  void initState() {
    super.initState();
    final storage = Provider.of<StorageService>(context, listen: false);
    _c = AvatarCreationController(
      ensureCardSaved: widget.ensureCardSaved,
      serializePortraitWrite: widget.serializePortraitWrite,
      repository: Provider.of<CharacterRepository>(context, listen: false),
      storage: storage,
      imageGen: Provider.of<ImageGenService>(context, listen: false),
      resolveVisionFire: () async {
        if (!mounted) return null;
        return resolveVisionFireWithExplainer(context);
      },
      peekVisionSupport: () {
        final llm = Provider.of<LLMProvider>(context, listen: false);
        return VisionSupportResolver.instance.peekForActiveLlm(backend: llm.activeBackend, storage: storage);
      },
      initialPrompt: widget.initialPrompt,
      card: widget.card,
      existingPortraitPath: widget.existingPortraitPath,
    );
    _c.addListener(_reportBusy);
    _c.init();
  }

  @override
  void dispose() {
    _c.removeListener(_reportBusy);
    if (_lastBusy) widget.onBusyChanged?.call(false);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = Provider.of<StorageService>(context, listen: false);
    return AnimatedBuilder(
      animation: Listenable.merge([_c, _c.promptController, storage]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortraitSection(controller: _c, onZoom: _showPortraitFullSize),
          if (_c.stage == AvatarRunStage.portraitReview) ...[
            const SizedBox(height: 16),
            AvatarPortraitReviewCard(controller: _c, onZoom: _showPortraitFullSize),
          ],
          const SizedBox(height: 16),
          ExpressionsSection(controller: _c),
          const SizedBox(height: 16),
          if (_c.ctaLabel != null && !_c.running) _cta(context),
          if (_c.stage != AvatarRunStage.idle && _c.stage != AvatarRunStage.portraitReview) ...[const SizedBox(height: 14), AvatarRunProgress(controller: _c)],
        ],
      ),
    );
  }

  Widget _cta(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton(
          onPressed: _c.canRun ? _c.run : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.creatorPalette?.amber ?? AppColors.formAccentOf(context),
            foregroundColor: context.creatorPalette?.amberInk ?? AppColors.onAccentOf(context),
            disabledBackgroundColor: context.creatorPalette?.raise ?? AppColors.surfaceContainerOf(context),
            disabledForegroundColor: context.creatorPalette?.muted ?? AppColors.textTertiary(context),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(_c.ctaLabel!, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 6),
        Text(
          'Runs in order, cancel anytime — whatever finished stays in the '
          'gallery.',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.creatorPalette?.muted ?? AppColors.textTertiary(context), fontSize: 11),
        ),
      ],
    );
  }

  void _showPortraitFullSize(BuildContext context, Uint8List bytes) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: GestureDetector(
          onTap: () => Navigator.of(ctx).pop(),
          child: InteractiveViewer(minScale: 0.8, maxScale: 6, child: Image.memory(bytes, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
