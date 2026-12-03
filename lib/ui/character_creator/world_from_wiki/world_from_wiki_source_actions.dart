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

import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/storage/settings/web_search_settings.dart';
import 'package:front_porch_ai/services/world_from_wiki/world_from_wiki.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_from_wiki_state.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_wizard_source.dart';

extension WorldFromWikiSourceActions on WorldFromWikiState {
  Future<WorldFromWikiEngine> engineFor(
    LLMService svc, {
    required int contextTokens,
    required WorldWikiDepth depth,
  }) async {
    final character = wizardSource.isCharacter;
    return WorldFromWikiEngine(
      source: character ? await characterPick.buildSource() : WikiWorldSource(wikiService()),
      llm: svc,
      contextTokens: contextTokens,
      depth: character ? worldCharacterDepth(depth) : depth,
      moment: momentController.text,
      mode: character ? characterPick.mode : null,
      onProgress: noteProgress,
    );
  }

  String? get sourcePickError =>
      wizardSource.isCharacter ? characterPick.pickError : (wikiUrl.trim().isEmpty ? 'Pick a wiki first.' : null);

  String get sourceLabel =>
      wizardSource.isCharacter ? characterPick.label : (wikiUrl.isEmpty ? '' : wikiHostLabel(wikiUrl));

  String get scoutLabel => !wizardSource.isCharacter
      ? 'Scout wiki'
      : characterPick.hasChat
      ? 'Skim chat'
      : 'Scout card';

  WikiSearchService wikiService() {
    final factory = wikiFactory;
    if (factory != null) return factory(wikiUrl);
    return WikiSearchService(getBaseUrl: () => wikiUrl, sendRequest: sendRequest);
  }
}
