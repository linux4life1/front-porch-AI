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
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/folder_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/story_pipeline_service.dart';
import 'package:front_porch_ai/services/story_repository.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/web/web_server_host.dart';
import 'package:front_porch_ai/services/world_repository.dart';

AppDatabase liveDatabase(BuildContext context) =>
    AppDatabase.current ?? Provider.of<AppDatabase>(context, listen: false);

Future<AppDatabase?> reopenAndRebindDatabase(BuildContext context, {bool cleanOrphanedImages = false}) async {
  try {
    await AppDatabase.closeAndReset();
    final newDb = await AppDatabase.instance();
    if (!context.mounted) return null;

    final charRepo = Provider.of<CharacterRepository>(context, listen: false);
    final folderService = Provider.of<FolderService>(context, listen: false);
    final personaService = Provider.of<UserPersonaService>(context, listen: false);
    final groupRepo = Provider.of<GroupChatRepository>(context, listen: false);
    final worldRepo = Provider.of<WorldRepository>(context, listen: false);

    charRepo.updateDatabase(newDb);
    folderService.updateDatabase(newDb);
    personaService.updateDatabase(newDb);
    groupRepo.updateDatabase(newDb);
    worldRepo.updateDatabase(newDb);
    final chatService = Provider.of<ChatService>(context, listen: false);
    final storyRepo = Provider.of<StoryRepository>(context, listen: false);
    chatService.updateDatabase(newDb);
    storyRepo.updateDatabase(newDb);
    Provider.of<StoryPipelineService>(context, listen: false).updateDatabase(newDb);
    Provider.of<WebServerHost>(context, listen: false).setDatabase(newDb);

    await charRepo.loadCharacters();
    if (cleanOrphanedImages) {
      await charRepo.cleanOrphanedPngs();
    }
    await folderService.reload();
    await personaService.reload();
    await groupRepo.reload();
    await worldRepo.loadWorlds();
    await storyRepo.loadProjects();
    await chatService.reloadCurrentSession();
    return newDb;
  } catch (e) {
    debugPrint('[DB] Rebind after database swap failed: $e');
    return null;
  }
}
