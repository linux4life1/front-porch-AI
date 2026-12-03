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

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart';

Future<void> pickStoragePath(BuildContext context) async {
  String? selectedDirectory = await GuardedPicker.getDirectoryPath(context, category: PickerPrefs.catDirectory);
  if (selectedDirectory != null) {
    if (context.mounted) {
      await AppDatabase.closeAndReset();
      if (!context.mounted) return;
      final refusal = await Provider.of<StorageService>(context, listen: false).setRootPath(selectedDirectory);
      if (!context.mounted) return;
      await reopenAndRebindDatabase(context);
      if (!context.mounted) return;
      if (refusal != null) {
        await showWarmDialog<void>(
          context,
          title: 'Storage folder not changed',
          icon: Icons.folder_off_outlined,
          content: Text(refusal),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
        );
        return;
      }
      Provider.of<BackendManager>(context, listen: false).checkBackendAvailability();
      Provider.of<ModelManager>(context, listen: false).refreshModels();
    }
  }
}

Future<void> toggleManagedBackend(BuildContext context, {required String? Function() pickedModel}) async {
  final koboldService = Provider.of<KoboldService>(context, listen: false);
  final backendManager = Provider.of<BackendManager>(context, listen: false);

  if (koboldService.isRunning || koboldService.isStarting) {
    await koboldService.stopKobold();
    return;
  }

  final engine = await backendManager.engineForStart();
  if (!context.mounted) return;
  if (engine == null) {
    backendManager.ensureEngineInstalled();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          backendManager.isDownloading
              ? 'The AI engine is still downloading — progress is in the corner chip. Launch again once it finishes.'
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

  final result = await koboldService.launch(engine, pickedModel: pickedModel());
  if (result.message != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message!)));
  }
}

Future<void> restartFromLaunchOptions(BuildContext ctx) async {
  final koboldService = Provider.of<KoboldService>(ctx, listen: false);
  final backendManager = Provider.of<BackendManager>(ctx, listen: false);
  final storage = Provider.of<StorageService>(ctx, listen: false);
  final messenger = ScaffoldMessenger.of(ctx);

  final problem = await koboldLaunchProblem(storage);
  final engine = await backendManager.engineForStart();
  if (problem != null || engine == null) {
    if (engine == null) backendManager.ensureEngineInstalled();
    final why = problem ?? 'The AI engine is downloading (see the corner).';
    messenger.showSnackBar(SnackBar(content: Text(why)));
    return;
  }

  final wasRunning = koboldService.isRunning;
  if (wasRunning) {
    await koboldService.stopKobold();
    await Future.delayed(const Duration(seconds: 1));
  }
  final result = await koboldService.launch(engine);
  messenger.showSnackBar(
    SnackBar(
      content: Text(result.message ?? (wasRunning ? 'Restarting backend with new settings…' : 'Starting backend…')),
    ),
  );
}
