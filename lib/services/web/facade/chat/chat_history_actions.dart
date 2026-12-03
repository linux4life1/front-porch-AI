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

import 'dart:async';
import 'dart:io';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/image/comfy_gguf_city96_gate.dart' show withoutCity96Ask;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';
import 'package:front_porch_ai/services/web/util/lorebook_json.dart';

class ChatHistoryActions {
  ChatHistoryActions(this._chat, this._hub, this._notify, {File? Function(String name)? resolveSavedImage})
    : _resolveSavedImage = resolveSavedImage;

  final ChatService _chat;
  final StreamHub? _hub;
  final void Function() _notify;
  final File? Function(String name)? _resolveSavedImage;

  Map<String, dynamic> variants(int messageIndex) => _chat.variantPickerPayload(messageIndex);

  Future<void> selectVariant(int messageIndex, int variantIndex) async {
    await _chat.selectVariant(messageIndex, variantIndex);
    _notify();
  }

  void regenerate({String? critique, String? webQuery, String? wikiQuery, bool mainCharacter = false}) {
    unawaited(
      withoutCity96Ask(
        () => mainCharacter
            ? _chat.regenerateMainCharacter(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery)
            : _chat.regenerateLastMessage(critique: critique, webQuery: webQuery, wikiQuery: wikiQuery),
      ).whenComplete(_notify),
    );
    _notify();
  }

  void impersonate(String prefix) {
    unawaited(
      _chat.impersonateUser(prefix: prefix, onToken: (acc) => _hub?.broadcastImpersonate(acc)).whenComplete(() {
        _hub?.broadcastImpersonateDone();
        _notify();
      }),
    );
    _notify();
  }

  Future<bool> reprocessNeeds(int index, String critique, {Set<String> onlyNeeds = const <String>{}}) async {
    final ok = await _chat.manualReprocessNeeds(index, critique, onlyNeeds: onlyNeeds);
    _notify();
    return ok;
  }

  Future<FeelingsRescore> reprocessFeelings(int index) async {
    final result = await _chat.reprocessFeelings(index);
    _notify();
    return result;
  }

  Future<bool> revertNeedsReprocess(int index) async {
    final ok = await _chat.revertNeedsReprocess(index);
    _notify();
    return ok;
  }

  void swipe(int messageIndex, int direction, {String? critique}) {
    withoutCity96Ask(() => _chat.swipeMessage(messageIndex, direction, critique: critique));
    _notify();
  }

  void edit(int index, String text) {
    _chat.editMessage(index, text);
    _notify();
  }

  void delete(int index) {
    _chat.deleteMessage(index);
    _notify();
  }

  void resolveImageReview(String? prompt) {
    _chat.resolveImagePromptReview(prompt);
    _notify();
  }

  Future<String?> craftStudioPrompt(String subject, String instruction) =>
      _chat.craftStudioPrompt(subject, instruction);

  Future<bool> insertImage(String filename, {String prompt = ''}) async {
    final file = _resolveSavedImage?.call(filename.trim());
    if (file == null) return false;
    await _chat.addGeneratedImageMessage(file.path, prompt);
    _notify();
    return true;
  }

  void setAuthorNote(String note, {int? strength, bool? enabled}) {
    _chat.setAuthorNote(note, strength: strength);
    if (enabled != null) _chat.setAuthorNoteEnabled(enabled);
    _notify();
  }

  Map<String, dynamic> chatLorebookRows() => {'entries': lorebookEntriesToJson(_chat.chatLorebook)};

  Future<bool> setChatLorebook(dynamic rowsJson) async {
    if (_chat.currentSessionId == null) return false;
    final built = buildLorebookFromJson(rowsJson);
    _chat.chatLorebook.entries
      ..clear()
      ..addAll(built?.entries ?? const []);
    await _chat.commitChatLorebookEdit();
    _notify();
    return true;
  }

  Future<bool> setThemeOverrides(Map<String, dynamic> json) async {
    if (_chat.currentSessionId == null) return false;
    _chat.sessionThemeOverrides = ChatThemeOverrides.fromJson(json);
    _notify();
    return true;
  }

  List<String> lorePreview(String draft) => [for (final e in _chat.previewLoreTriggers(draft)) e.displayName];
}
