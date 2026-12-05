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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';

void saveGpuLayersText(StorageService storage, String text) {
  final layers = int.tryParse(text);
  if (layers == null) return;
  storage.backendSettings.setGpuLayers(layers);
}

void saveContextSizeText(StorageService storage, String text) {
  final tokens = int.tryParse(text);
  if (tokens == null || tokens <= 0) return;
  storage.backendSettings.setContextSize(tokens);
}

Future<void> restartKoboldBackend(BuildContext context, {required String? Function() pickedModel}) async {
  final koboldService = Provider.of<KoboldService>(context, listen: false);
  final backendManager = Provider.of<BackendManager>(context, listen: false);

  final engine = await backendManager.engineForStart();
  if (!context.mounted) return;
  if (engine == null) {
    backendManager.ensureEngineInstalled();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          backendManager.isDownloading
              ? 'The AI engine is still downloading — progress is in the corner chip.'
              : 'The AI engine isn\'t installed yet — downloading it now in the background (see the corner chip).',
        ),
      ),
    );
    return;
  }

  final storage = Provider.of<StorageService>(context, listen: false);

  final problem = await koboldLaunchProblem(storage, pickedModel: pickedModel());
  if (problem != null) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
    return;
  }

  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);

  if (koboldService.isRunning) {
    await koboldService.stopKobold();
  }

  await Future.delayed(const Duration(seconds: 1));

  final result = await koboldService.launch(engine, pickedModel: pickedModel());
  if (context.mounted) navigator.pop();
  messenger.showSnackBar(SnackBar(content: Text(result.message ?? 'Restarting backend with new settings...')));
}
