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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/ui_settings.dart';

extension SidebarWireFields on UiSettings {
  Map<String, Object> get sidebarWireFields => {
    'sidebarOrder': sidebarOrder,
    'sidebarLeafOrder': sidebarLeafOrder,
    'webSidebarOrder': webSidebarOrder,
    'webSidebarToolsOrder': webSidebarToolsOrder,
    'sidebarLayoutLocked': sidebarLayoutLocked,
  };
}

Future<void> applySidebarOrderWrite(StorageService storage, Map<String, dynamic> body) async {
  final ui = storage.uiSettings;

  final order = body['sidebarOrder'];
  if (order is List) {
    await ui.setSidebarOrder([
      for (final id in order)
        if (id is String && id.isNotEmpty) id,
    ]);
  }

  final leaf = body['sidebarLeafOrder'];
  if (leaf is Map) {
    for (final container in const ['story_tools', 'journal_memory']) {
      final list = leaf[container];
      if (list is List) {
        await ui.setSidebarLeafOrder(container, [
          for (final id in list)
            if (id is String && id.isNotEmpty) id,
        ]);
      }
    }
  }

  final webOrder = body['webSidebarOrder'];
  if (webOrder is List) {
    await ui.setWebSidebarOrder([
      for (final id in webOrder)
        if (id is String && id.isNotEmpty) id,
    ]);
  }

  final webTools = body['webSidebarToolsOrder'];
  if (webTools is List) {
    await ui.setWebSidebarToolsOrder([
      for (final id in webTools)
        if (id is String && id.isNotEmpty) id,
    ]);
  }

  if (body['resetSidebarLayout'] == true) {
    await ui.resetSidebarLayout();
  }

  final locked = body['sidebarLayoutLocked'];
  if (locked is bool) {
    await ui.setSidebarLayoutLocked(locked);
  }
}
