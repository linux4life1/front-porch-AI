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

import 'package:flutter/widgets.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/web_server_host.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:provider/provider.dart';

Future<void> checkForAppUpdates(BuildContext context) async {
  final updateService = Provider.of<UpdateService>(context, listen: false);
  await updateService.initialize();

  if (!UpdateService.isSupported) return;
  if (!updateService.autoCheckEnabled) return;

  final hasUpdate = await updateService.checkForUpdate();
  if (hasUpdate && context.mounted) {
    await UpdateDialog.show(context);
  }
}

Future<void> checkKoboldEngine(BuildContext context) async {
  final manager = Provider.of<BackendManager>(context, listen: false);
  final gate = await manager.updateGate();
  if (gate == KoboldUpdateGate.nothing || !context.mounted) return;
  await KoboldUpdateDialog.show(context, manager, gate);
}

Future<void> autoStartWebServer(BuildContext context) async {
  final storage = Provider.of<StorageService>(context, listen: false);
  await storage.initialized;
  if (!storage.webServerSettings.webServerEnabled) return;

  final webServer = Provider.of<WebServerHost>(context, listen: false);
  await webServer.startSafely(storage.webServerSettings.webServerPort, isAutoStart: true);
}
