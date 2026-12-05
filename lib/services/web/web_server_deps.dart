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

import 'package:shelf/shelf.dart' as shelf;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';
import 'package:front_porch_ai/services/web/tunnels/tunnel_manager.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebServerDeps {
  WebServerDeps({
    required this.storage,
    required this.db,
    required this.auth,
    this.streamHub,
    this.characterFacade,
    this.characterAuthoringFacade,
    this.characterLibraryFacade,
    this.chargenFacade,
    this.chatFacade,
    this.chatPackageFacade,
    this.porchFacade,
    this.personaConversionFacade,
    this.chatToolsFacade,
    this.groupFacade,
    this.settingsFacade,
    this.stoopFacade,
    this.worldFacade,
    this.worldFromWikiFacade,
    this.backendFacade,
    this.imageFacade,
    this.voiceFacade,
    this.storyFacade,
    this.storyExportFacade,
    this.tunnelManager,
    this.onClientActive,
  });

  final StorageService storage;
  final AppDatabase db;
  final AuthService auth;

  final StreamHub? streamHub;

  final CharacterFacade? characterFacade;

  final CharacterAuthoringFacade? characterAuthoringFacade;

  final CharacterLibraryFacade? characterLibraryFacade;

  final ChargenFacade? chargenFacade;

  final ChatFacade? chatFacade;

  final ChatPackageFacade? chatPackageFacade;

  final PorchFacade? porchFacade;

  final PersonaConversionFacade? personaConversionFacade;

  final ChatToolsFacade? chatToolsFacade;

  final GroupFacade? groupFacade;

  final SettingsFacade? settingsFacade;

  final StoopFacade? stoopFacade;

  final WorldFacade? worldFacade;

  final WorldFromWikiFacade? worldFromWikiFacade;

  final BackendFacade? backendFacade;

  final ImageFacade? imageFacade;

  final VoiceFacade? voiceFacade;

  final StoryFacade? storyFacade;

  final StoryExportFacade? storyExportFacade;

  final TunnelManager? tunnelManager;

  final void Function(String? ip, String info)? onClientActive;

  bool isSecure(shelf.Request request) {
    if (request.requestedUri.scheme == 'https') return true;
    if (request.headers['x-forwarded-proto']?.toLowerCase() != 'https') {
      return false;
    }
    return requestPeerIsLoopback(request);
  }
}
