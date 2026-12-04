// Shared ChatService construction for the OpenRouter/FakeBackend chat tests.
// The 150+ chat unit tests each hand-typed this exact cascade; it lives here once.

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';

ChatService buildTestChatService(
  AppDatabase db,
  StorageService storage, {
  CharacterRepository? repository,
  LLMService? llm,
}) {
  final chat = ChatService(
    KoboldService(storage),
    UserPersonaService(db),
    storage,
    WorldRepository(storage, db),
  )..setDatabase(db);
  if (repository != null) chat.setCharacterRepository(repository);
  if (llm != null) chat.testLlmServiceOverride = llm;
  return chat;
}
