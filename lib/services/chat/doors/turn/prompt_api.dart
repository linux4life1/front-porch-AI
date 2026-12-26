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
import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServicePrompts on ChatService {
  ContextViewerSnapshot? replyContextSnapshot(int index) =>
      promptAssembler.budget.replyContextSnapshot(index);

  String? get promptPickerPendingFor =>
      promptAssembler.source.promptPickerPendingFor;

  Future<void> applyPromptSourceChoice({
    String? preset,
    bool remember = false,
    bool askEveryChat = false,
  }) => promptAssembler.source.applyPromptSourceChoice(
    preset: preset,
    remember: remember,
    askEveryChat: askEveryChat,
  );

  Future<bool> setPromptSource({String? source, bool? amendments}) =>
      promptAssembler.source.setPromptSource(
        source: source,
        amendments: amendments,
      );

  Map<String, Object?>? get promptSourceJson =>
      promptAssembler.source.promptSourceJson;

  void setAuthorNote(String note, {int? strength}) =>
      promptAssembler.blocks.setAuthorNote(note, strength: strength);
  void setAuthorNoteText(String note) =>
      promptAssembler.blocks.setAuthorNoteText(note);
  void flushAuthorNote() => promptAssembler.blocks.flushAuthorNote();
  void setAuthorNoteEnabled(bool on) =>
      promptAssembler.blocks.setAuthorNoteEnabled(on);

  List<String> get lastLoreOverflow => promptAssembler.lastLoreOverflow;
  int get lastLoreTokens => promptAssembler.lastLoreTokens;
  int get lastLoreBudget => promptAssembler.lastLoreBudget;
}
