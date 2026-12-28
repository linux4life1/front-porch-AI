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
import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod;
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/audiobook_generator_service.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/services/download_manager.dart';
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/setup_service.dart';
import 'package:front_porch_ai/services/web/web_server_host.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'web_server_host_factory.dart';

Widget buildRootWidget(AppDatabase db, bool needsMigration, {required Widget app, SharedPreferences? bootPrefs}) {
  AppDatabase voiceSaveDatabase() => AppDatabase.current ?? db;
  Future<bool> isVoiceReferenced(String id) async {
    final database = voiceSaveDatabase();
    if (await database.hasCommittedCharacterVoice(id)) return true;
    final characters = database.select(database.characters)
      ..where((row) => row.ttsVoice.equals(id))
      ..limit(1);
    if (await characters.getSingleOrNull() != null) return true;
    final members = database.select(database.groupMembers)
      ..where((row) => row.ttsVoice.equals(id))
      ..limit(1);
    return await members.getSingleOrNull() != null;
  }

  TtsService buildSpeech(BuildContext context, StorageService storage, VoiceManager voices) {
    final repository = context.read<CharacterRepository>();
    return TtsService(
      storage,
      voices,
      isVoiceReferenced: isVoiceReferenced,
      voiceSaveDatabase: voiceSaveDatabase,
      castCards: () {
        if (repository.isLoading || !repository.libraryLoaded) {
          throw StateError('The card library is still loading. Refresh voices when it finishes.');
        }
        return repository.characters;
      },
    );
  }

  ChatService? wiredChat;
  LLMProvider? wiredChatLlm;
  void wireChatToLlmProvider(ChatService chat, LLMProvider llm) {
    if (identical(wiredChat, chat) && identical(wiredChatLlm, llm)) return;
    wiredChat = chat;
    wiredChatLlm = llm;
    chat.setLLMProvider(llm);
    llm.isGenerationActive = () => chat.isGenerating;
  }

  LLMService? storyLlmService;
  AppDatabase? storyDb;
  StoryPipelineService buildStoryPipeline(BuildContext context, LLMProvider llmProvider, StorageService storage) {
    final liveDb = AppDatabase.current ?? db;
    storyLlmService = llmProvider.activeService;
    storyDb = liveDb;
    return buildStoryPipelineService(
      repository: Provider.of<StoryRepository>(context, listen: false),
      llm: llmProvider,
      storage: storage,
      embeddings: Provider.of<EmbeddingService>(context, listen: false),
      db: liveDb,
      worlds: Provider.of<WorldRepository>(context, listen: false),
    );
  }

  return riverpod.ProviderScope(
    child: MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        Provider<bool>.value(value: needsMigration), // migration flag
        ChangeNotifierProvider(create: (_) => StorageService(bootPrefs: bootPrefs)),
        ChangeNotifierProvider(create: (_) => AppState()),
        ChangeNotifierProvider(create: (_) => AuthState()..init()),
        ChangeNotifierProxyProvider<StorageService, DownloadManager>(
          create: (context) => DownloadManager(targetDir: Provider.of<StorageService>(context, listen: false).modelsDir.path),
          update: (context, storage, previous) => (previous ?? DownloadManager(targetDir: storage.modelsDir.path))..targetDir = storage.modelsDir.path,
        ),
        ChangeNotifierProxyProvider<StorageService, KoboldService>(
          create: (context) => KoboldService(Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) => previous ?? KoboldService(storage),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final hardware = HardwareService();
            context.read<KoboldService>()
              ..hardwareInfo = (() => hardware.hardwareInfo)
              ..hardwareWhenKnown = hardware.whenKnown
              ..readFreeMemory = () async {
                final storage = context.read<StorageService>();
                final free = await hardware.readFreeMemory(gpuId: storage.backendSettings.gpuId);
                hardware.freeBeforeEngine = free;
                return free;
              };
            return hardware;
          },
        ),
        Provider<StoopAnalytics>(create: (ctx) => StoopAnalytics(ctx.read<AuthState>(), ctx.read<HardwareService>()), dispose: (_, s) => s.dispose()),
        ChangeNotifierProxyProvider<StorageService, CharacterRepository>(
          create: (context) => openCharacterRepository(db, Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) => previous ?? openCharacterRepository(db, storage),
        ),
        ChangeNotifierProvider(create: (context) => UserPersonaService(db)),
        ChangeNotifierProxyProvider<StorageService, GroupChatRepository>(
          create: (context) => GroupChatRepository(Provider.of<StorageService>(context, listen: false), db),
          update: (context, storage, previous) => previous ?? GroupChatRepository(storage, db),
        ),
        ChangeNotifierProvider(create: (context) => FolderService(db)),
        ChangeNotifierProxyProvider3<CharacterRepository, StorageService, GroupChatRepository, WorldRepository>(
          create: (context) {
            final repo = WorldRepository(Provider.of<StorageService>(context, listen: false), db);
            repo.setCharacterRepository(Provider.of<CharacterRepository>(context, listen: false));
            repo.setGroupChatRepository(Provider.of<GroupChatRepository>(context, listen: false));
            return repo;
          },
          update: (context, charRepo, storage, groups, previous) {
            final newRepo = previous ?? WorldRepository(storage, db);
            newRepo.setCharacterRepository(charRepo);
            newRepo.setGroupChatRepository(groups);
            return newRepo;
          },
        ),
        ChangeNotifierProvider<EmbeddingService>(create: (context) => EmbeddingService(Provider.of<StorageService>(context, listen: false))),
        ChangeNotifierProxyProvider<StorageService, BackendManager>(
          create: (context) => BackendManager(Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) => previous ?? BackendManager(storage),
        ),
        ChangeNotifierProxyProvider<StorageService, OpenCodeManager>(
          create: (context) => OpenCodeManager(rootPath: Provider.of<StorageService>(context, listen: false).rootPath ?? ''),
          update: (context, storage, previous) {
            final root = storage.rootPath ?? '';
            if (previous != null && previous.closet.rootPath == root) {
              return previous;
            }
            previous?.dispose();
            return OpenCodeManager(rootPath: root);
          },
        ),
        ChangeNotifierProxyProvider2<StorageService, DownloadManager, ModelManager>(
          create: (context) => ModelManager(Provider.of<StorageService>(context, listen: false), Provider.of<DownloadManager>(context, listen: false)),
          update: (context, storage, downloadManager, previous) => previous ?? ModelManager(storage, downloadManager),
        ),
        ChangeNotifierProvider(create: (_) => OpenRouterService()),
        ChangeNotifierProxyProvider4<KoboldService, OpenRouterService, StorageService, BackendManager, LLMProvider>(
          create: (context) => LLMProvider(
            Provider.of<KoboldService>(context, listen: false),
            Provider.of<OpenRouterService>(context, listen: false),
            Provider.of<StorageService>(context, listen: false),
            Provider.of<BackendManager>(context, listen: false),
          ),
          update: (context, kobold, openRouter, storage, backend, previous) => previous ?? LLMProvider(kobold, openRouter, storage, backend),
        ),
        ChangeNotifierProxyProvider4<KoboldService, UserPersonaService, StorageService, WorldRepository, ChatService>(
          create: (context) {
            final chatService = ChatService(
              Provider.of<KoboldService>(context, listen: false),
              Provider.of<UserPersonaService>(context, listen: false),
              Provider.of<StorageService>(context, listen: false),
              Provider.of<WorldRepository>(context, listen: false),
            );
            chatService.setDatabase(db);
            wireChatToLlmProvider(chatService, Provider.of<LLMProvider>(context, listen: false));
            chatService.setCharacterRepository(Provider.of<CharacterRepository>(context, listen: false));
            chatService.setGroupChatRepository(Provider.of<GroupChatRepository>(context, listen: false));
            try {
              final storage = Provider.of<StorageService>(context, listen: false);
              final memoryService = MemoryService(Provider.of<EmbeddingService>(context, listen: false), storage, db);
              chatService.setMemoryService(memoryService);
            } catch (_) {
              /* no-op */
            }
            return chatService;
          },
          update: (context, kobold, persona, storage, worldRepo, previous) {
            if (previous != null) {
              wireChatToLlmProvider(previous, Provider.of<LLMProvider>(context, listen: false));
              previous.setCharacterRepository(Provider.of<CharacterRepository>(context, listen: false));
              previous.setGroupChatRepository(Provider.of<GroupChatRepository>(context, listen: false));
              try {
                previous.setTtsService(Provider.of<TtsService>(context, listen: false));
              } catch (_) {
                /* no-op */
              }
              return previous;
            }
            final chatService = ChatService(kobold, persona, storage, worldRepo);
            chatService.setDatabase(db);
            wireChatToLlmProvider(chatService, Provider.of<LLMProvider>(context, listen: false));
            chatService.setCharacterRepository(Provider.of<CharacterRepository>(context, listen: false));
            chatService.setGroupChatRepository(Provider.of<GroupChatRepository>(context, listen: false));
            return chatService;
          },
        ),
        ChangeNotifierProxyProvider<StorageService, ExpressionClassifierService>(
          create: (context) => ExpressionClassifierService(Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) => previous ?? ExpressionClassifierService(storage),
        ),
        ChangeNotifierProxyProvider3<StorageService, BackendManager, KoboldService, SetupService>(
          create: (context) => SetupService(
            Provider.of<StorageService>(context, listen: false),
            Provider.of<BackendManager>(context, listen: false),
            Provider.of<KoboldService>(context, listen: false),
          ),
          update: (context, storage, backend, kobold, previous) => previous ?? SetupService(storage, backend, kobold),
        ),
        ChangeNotifierProvider(create: (_) => UpdateService()),
        ChangeNotifierProxyProvider<StorageService, VoiceManager>(
          create: (context) => VoiceManager(Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) => previous ?? VoiceManager(storage),
        ),
        ChangeNotifierProxyProvider2<StorageService, VoiceManager, TtsService>(
          create: (context) => buildSpeech(context, context.read<StorageService>(), context.read<VoiceManager>()),
          update: (context, storage, voiceManager, previous) => previous ?? buildSpeech(context, storage, voiceManager),
        ),
        ChangeNotifierProxyProvider2<TtsService, StorageService, AudiobookGeneratorService>(
          create: (context) => AudiobookGeneratorService(Provider.of<TtsService>(context, listen: false), Provider.of<StorageService>(context, listen: false)),
          update: (context, tts, storage, previous) => previous ?? AudiobookGeneratorService(tts, storage),
        ),
        ChangeNotifierProxyProvider<StorageService, SttService>(
          create: (context) => SttService(Provider.of<StorageService>(context, listen: false)),
          update: (context, storage, previous) {
            return previous ?? SttService(storage);
          },
        ),
        ChangeNotifierProxyProvider<StorageService, ImageGenService>(
          create: (context) {
            return ImageGenService(Provider.of<StorageService>(context, listen: false));
          },
          update: (context, storage, previous) {
            return previous ?? ImageGenService(storage);
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final repo = StoryRepository(db);
            repo.loadProjects();
            return repo;
          },
        ),
        ChangeNotifierProxyProvider2<LLMProvider, StorageService, StoryPipelineService>(
          create: (context) =>
              buildStoryPipeline(context, Provider.of<LLMProvider>(context, listen: false), Provider.of<StorageService>(context, listen: false)),
          update: (context, llmProvider, storage, previous) {
            if (previous != null && identical(storyLlmService, llmProvider.activeService) && identical(storyDb, AppDatabase.current ?? db)) {
              return previous;
            }
            return buildStoryPipeline(context, llmProvider, storage);
          },
        ),
        ChangeNotifierProxyProvider<StoryPipelineService, WebServerHost>(
          create: (context) => createWiredWebServerHost(context, db),
          update: (context, storyPipeline, previous) => (previous ?? createWiredWebServerHost(context, db))..setStoryPipelineService(storyPipeline),
        ),
      ],
      child: app,
    ),
  );
}
