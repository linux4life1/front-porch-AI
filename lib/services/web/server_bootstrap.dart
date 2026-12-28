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

import 'routes/voice_creation_routes.dart';
import 'routes/archive_search_routes.dart';

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/middleware/auth_middleware.dart';
import 'package:front_porch_ai/services/web/middleware/cors_middleware.dart';
import 'package:front_porch_ai/services/web/middleware/gzip_middleware.dart';
import 'package:front_porch_ai/services/web/middleware/security_headers.dart';
import 'package:front_porch_ai/services/web/routes/routes.dart';
import 'package:front_porch_ai/services/web/routes/user_audio_routes.dart';
import 'package:front_porch_ai/services/web/util/util.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

shelf.Handler buildWebHandler(WebServerDeps deps) {
  final staticRoutes = StaticRoutes();

  final thumbnails = ThumbnailCache(deps.storage.webThumbnailCacheDir);

  final router = Router(
    notFoundHandler: (shelf.Request request) {
      if (request.url.path.startsWith('api/')) {
        return JsonResponse.error(404, 'Not found');
      }
      return staticRoutes.handle(request);
    },
  );

  WebAuthRoutes(deps, router);
  if (deps.streamHub != null) StreamRoutes(deps, router);
  if (deps.characterFacade != null) {
    WebCharacterRoutes(
      deps.characterFacade!,
      router,
      thumbnails: thumbnails,
      voiceCreation: deps.voiceFacade?.voiceCreation,
      authoring: deps.characterAuthoringFacade,
      library: deps.characterLibraryFacade,
    );
  }
  if (deps.characterAuthoringFacade != null) {
    WebCharacterAvatarRoutes(deps.characterAuthoringFacade!, router);
  }
  if (deps.chargenFacade != null) WebChargenRoutes(deps.chargenFacade!, router);
  if (deps.chatFacade != null) {
    WebChatRoutes(deps.chatFacade!, router);
    WebChatOverlayRoutes(deps.chatFacade!, router);
    WebChatPromptSourceRoutes(deps.chatFacade!, router);
    WebChatSearchRoutes(deps.chatFacade!, router);
    WebArchiveSearchRoutes(router, database: () async => deps.db);
    WebTokenAltsRoutes(deps.chatFacade!, router);
  }
  if (deps.chatPackageFacade != null) {
    WebChatPackageRoutes(deps.chatPackageFacade!, router);
  }
  if (deps.porchFacade != null) WebPorchRoutes(deps.porchFacade!, router);
  if (deps.personaConversionFacade != null) {
    WebPersonaConvertRoutes(deps.personaConversionFacade!, router);
  }
  if (deps.chatToolsFacade != null) {
    WebChatToolsRoutes(deps.chatToolsFacade!, router);
  }
  if (deps.groupFacade != null) {
    WebGroupRoutes(deps.groupFacade!, router, thumbnails: thumbnails, voiceCreation: deps.voiceFacade?.voiceCreation);
  }
  if (deps.settingsFacade != null) {
    WebSettingsRoutes(deps, router);
    WebSavedPromptRoutes(deps.storage, router);
    WebBackupRoutes(deps, router);
    WebGenPresetRoutes(
      GenPresetsFacade(deps.storage),
      GenPresetChat(deps.storage, deps.chatFacade?.chat),
      router,
    );
  }
  if (deps.stoopFacade != null) WebStoopRoutes(deps.stoopFacade!, router);
  if (deps.worldFacade != null) WebWorldRoutes(deps.worldFacade!, router);
  if (deps.worldFromWikiFacade != null) {
    WebWorldFromWikiRoutes(deps.worldFromWikiFacade!, router);
  }
  if (deps.backendFacade != null || deps.imageFacade != null) {
    WebBackendRoutes(
      deps,
      router,
      backend: deps.backendFacade,
      image: deps.imageFacade,
    );
  }
  if (deps.backendFacade != null) {
    WebSpeedTestRoutes(deps.backendFacade!, router);
    XaiRoutes(
      router,
      auth: deps.auth,
      superGrok: deps.backendFacade!.superGrok,
    );
  }
  if (deps.voiceFacade case final voice?) {
    WebVoiceRoutes(voice, router);
    WebVoiceCreationRoutes(voice.voiceCreation, router);
  }
  if (deps.storyFacade != null) {
    WebStoryStudioRoutes(deps.storyFacade!, router);
    WebStoryRoutes(deps.storyFacade!, router);
  }
  if (deps.storyExportFacade != null) {
    WebStoryExportRoutes(deps.storyExportFacade!, router);
  }
  if (deps.tunnelManager != null) {
    WebRemoteRoutes(deps, deps.tunnelManager!, router);
  }
  UserAudioRoutes(deps, router);
  return shelf.Pipeline()
      .addMiddleware(const CorsMiddleware().middleware)
      .addMiddleware(SecurityHeaders(deps).middleware)
      .addMiddleware(WebAuthMiddleware(deps).middleware)
      .addMiddleware(const GzipMiddleware().middleware)
      .addHandler(router.call);
}
