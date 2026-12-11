// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class ZonosModelDownload extends StatefulWidget {
  const ZonosModelDownload({super.key, required this.tts});

  final TtsService tts;

  @override
  State<ZonosModelDownload> createState() => _ZonosModelDownloadState();
}

class _ZonosModelDownloadState extends State<ZonosModelDownload> {
  final _statusFocus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _statusFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.tts.zonosModelStatus;
    final size = (ZonosModelPack.totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
    final percentage = model.progress == null ? null : (model.progress! * 100).floor();
    final text = switch (model.phase) {
      ZonosModelPhase.checking => 'Checking ZONOS3 model files…',
      ZonosModelPhase.missing => '$size GiB download required for ZONOS3 voices.',
      ZonosModelPhase.downloading => 'Downloading ZONOS3 model${percentage == null ? '' : ' ($percentage%)'}…',
      ZonosModelPhase.verifying => 'Verifying ZONOS3 model files…',
      ZonosModelPhase.ready => 'ZONOS3 model ready',
      ZonosModelPhase.repair => 'ZONOS3 model ready. Accent files need repair.',
      ZonosModelPhase.failed => 'ZONOS3 model download or verification failed.',
    };
    final busy = switch (model.phase) {
      ZonosModelPhase.checking || ZonosModelPhase.downloading || ZonosModelPhase.verifying => true,
      _ => false,
    };
    final ready = model.phase == ZonosModelPhase.ready || model.phase == ZonosModelPhase.repair;
    final action = switch (model.phase) {
      ZonosModelPhase.missing => 'Download',
      ZonosModelPhase.repair => 'Repair',
      ZonosModelPhase.failed => 'Retry download',
      _ => null,
    };
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.surfaceContainerOf(context), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ready ? Icons.check_circle : Icons.info_outline, color: ready ? AppColors.logReady : AppColors.textTertiary(context), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Focus(
                  focusNode: _statusFocus,
                  child: Semantics(liveRegion: true, child: Text(text)),
                ),
              ),
            ],
          ),
          if (busy) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: model.phase == ZonosModelPhase.downloading ? model.progress : null, semanticsLabel: text),
          ],
          if (model.error case final error?) Padding(padding: const EdgeInsets.only(top: 6), child: SelectableText(error)),
          if (action != null) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () {
                _statusFocus.requestFocus();
                widget.tts.downloadZonosModels();
              },
              icon: const Icon(Icons.download, size: 16),
              label: Text(action),
            ),
          ],
        ],
      ),
    );
  }
}
