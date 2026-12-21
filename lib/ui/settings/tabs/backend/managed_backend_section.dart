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
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/gen_presets/gen_presets.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/gen_presets/gen_presets.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/ui/settings/widgets/section_header.dart';
import 'package:front_porch_ai/ui/dialogs/kcpps_editor/kcpps_editor.dart';

import 'kobold_status_card.dart';

class ManagedBackendSection extends StatelessWidget {
  const ManagedBackendSection({
    super.key,
    required this.selectedModelPath,
    required this.localPresets,
    required this.onModelSelected,
    required this.onVisionChanged,
    required this.onScanPresets,
    required this.onKcppsChanged,
    required this.onKcppsExternalClear,
    required this.onKcppsBrowsePicked,
    required this.onKcppsModelStatusChanged,
    required this.onPresetsSaved,
    required this.onToggleBackend,
    required this.kcppsModelExists,
  });

  final String? selectedModelPath;
  final List<File> localPresets;
  final ValueChanged<String?> onModelSelected;
  final VoidCallback onVisionChanged;
  final VoidCallback onScanPresets;
  final ValueChanged<String?> onKcppsChanged;
  final VoidCallback onKcppsExternalClear;
  final ValueChanged<String> onKcppsBrowsePicked;
  final ValueChanged<bool> onKcppsModelStatusChanged;

  final VoidCallback onPresetsSaved;
  final VoidCallback onToggleBackend;

  final bool kcppsModelExists;

  @override
  Widget build(BuildContext context) {
    final storageService = Provider.of<StorageService>(context);
    final modelManager = Provider.of<ModelManager>(context);
    final backendManager = Provider.of<BackendManager>(context);
    final koboldService = Provider.of<KoboldService>(context);
    final theme = Theme.of(context);

    final anyRunning = koboldService.isRunning || koboldService.isStarting;
    final canStart = (storageService.backendSettings.kcppsHasModel && kcppsModelExists) || selectedModelPath != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const SectionHeader('Koboldcpp Backend'),
        const SizedBox(height: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (backendManager.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Text(backendManager.error!, style: TextStyle(color: AppColors.negativeAccentOf(context))),
              ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        backendManager.backendPath != null
                            ? 'Status: Ready${backendManager.localVersionDisplay.isNotEmpty ? ' (${backendManager.localVersionDisplay})' : ''}'
                            : 'Status: Missing',
                        style: TextStyle(
                          color: backendManager.backendPath != null ? AppColors.bondHighOf(context) : AppColors.taskAccentOf(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (backendManager.backendPath != null)
                        Text(backendManager.backendPath!, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                if (backendManager.isDownloading || backendManager.isCheckingVersion)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  ElevatedButton(
                    onPressed: backendManager.backendPath == null
                        ? () => backendManager.downloadBackend()
                        : backendManager.versionError != null || backendManager.remoteVersion == null
                        ? () => backendManager.checkForUpdates()
                        : backendManager.isUpdateAvailable
                        ? () => backendManager.downloadBackend()
                        : () async {
                            // Issue #826: an up-to-date button must still
                            // re-check on tap and confirm when nothing
                            // changed; a second tap mid-check is dropped by
                            // the guard in KoboldReleaseCheck.run.
                            await backendManager.checkForUpdates();
                            if (context.mounted && backendManager.versionError == null && !backendManager.isUpdateAvailable) {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You are up to date.')));
                            }
                          },
                    child: Text(
                      backendManager.backendPath == null
                          ? 'Download'
                          : backendManager.versionError != null
                          ? 'Check (failed)'
                          : backendManager.remoteVersion == null
                          ? 'Check for Updates'
                          : backendManager.isUpdateAvailable
                          ? 'Update to v${backendManager.remoteVersion}'
                          : 'Up to date',
                    ),
                  ),
              ],
            ),
            if (backendManager.isDownloading)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: LinearProgressIndicator(value: backendManager.downloadProgress),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          tileColor: AppColors.cardOf(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: const Text('Auto-start model on launch', style: TextStyle(fontSize: 14)),
          subtitle: Text('Automatically load the last used model when the app starts', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
          value: storageService.backendSettings.autostartBackend,
          activeTrackColor: AppColors.porchAmberOf(context),
          onChanged: (val) {
            storageService.backendSettings.setAutostartBackend(val);
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          tileColor: AppColors.cardOf(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: const Text('Auto-start on chat open', style: TextStyle(fontSize: 14)),
          subtitle: Text('Automatically start the backend when entering a chat', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
          value: storageService.backendSettings.autostartOnChatOpen,
          activeTrackColor: AppColors.porchAmberOf(context),
          onChanged: (val) {
            storageService.backendSettings.setAutostartOnChatOpen(val);
          },
        ),
        const SizedBox(height: 24),
        _ModelSelection(
          models: modelManager,
          selectedModelPath: selectedModelPath,
          showManagedByKcpps: storageService.backendSettings.kcppsHasModel && kcppsModelExists,
          onChanged: onModelSelected,
        ),
        const SizedBox(height: 12),
        VisionProjectorField(modelPath: selectedModelPath, storage: storageService, onChanged: onVisionChanged),
        const SizedBox(height: 16),
        const KoboldStatusCard(),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SectionHeader('Configuration Preset'),
            TextButton.icon(
              onPressed: onScanPresets,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Rescan', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textTertiary(context),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        KcppsSelector(
          storage: storageService,
          localPresets: localPresets,
          hint: 'None (Use App Settings)',
          onChanged: onKcppsChanged,
          onExternalClear: onKcppsExternalClear,
          onBrowsePicked: onKcppsBrowsePicked,
          onModelStatusChanged: onKcppsModelStatusChanged,
        ),
        if (selectedModelPath case final path?) ModelGenPresetPicker(modelKey: ChatModelId.local(path).key),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () async {
              if (await showKcppsPresets(context)) onPresetsSaved();
            },
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('KoboldCpp presets…'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textSecondary(context),
              side: BorderSide(color: AppColors.borderOf(context)),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: anyRunning
                ? onToggleBackend
                : backendManager.backendPath == null || !canStart
                ? null
                : onToggleBackend,
            icon: Icon(anyRunning ? Icons.stop : Icons.play_arrow),
            label: Text(anyRunning ? 'Stop Backend' : 'Start Backend'),
            style: ElevatedButton.styleFrom(
              backgroundColor: anyRunning ? AppColors.negativeAccentOf(context).withValues(alpha: 0.85) : AppColors.bondHighOf(context).withValues(alpha: 0.85),
              foregroundColor: StatusColors.onFill,
              padding: const EdgeInsets.symmetric(vertical: 20),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader('Process Logs'),
        const SizedBox(height: 8),
        Consumer<KoboldService>(builder: (context, ks, child) => LogView(logs: ks.logs)),
      ],
    );
  }
}

class _ModelSelection extends StatefulWidget {
  const _ModelSelection({required this.models, required this.selectedModelPath, required this.showManagedByKcpps, required this.onChanged});

  final ModelManager models;
  final String? selectedModelPath;
  final bool showManagedByKcpps;
  final ValueChanged<String?> onChanged;

  @override
  State<_ModelSelection> createState() => _ModelSelectionState();
}

class _ModelSelectionState extends State<_ModelSelection> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.models.refreshModels());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SectionHeader('Model Selection'),
            TextButton.icon(
              key: const ValueKey('model-rescan'),
              onPressed: () => unawaited(widget.models.refreshModels()),
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Rescan', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textTertiary(context),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ModelSelector(
          models: widget.models.models,
          selectedModelPath: widget.selectedModelPath,
          showManagedByKcpps: widget.showManagedByKcpps,
          onChanged: widget.onChanged,
        ),
      ],
    );
  }
}
