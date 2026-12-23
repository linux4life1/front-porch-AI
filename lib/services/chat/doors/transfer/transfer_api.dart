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

library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServiceSillyTavern on ChatService {
  String? exportToSillyTavern() => chatPackager.exportToSillyTavern();
}

extension ChatServiceChatPackage on ChatService {
  Future<Uint8List?> exportToFpchat() => chatPackager.exportToFpchat();

  Future<String?> exportChatPlainText({String? platformLabel}) =>
      chatPackager.exportPlainText(platformLabel: platformLabel);

  Future<String?> exportChatHtml({String? platformLabel}) =>
      chatPackager.exportHtml(platformLabel: platformLabel);
}

extension ChatServiceChatPackageImport on ChatService {
  Future<({bool fullRestore, String? warning})> importChatPackage(
    Uint8List bytes, {
    Future<bool> Function(String packageName, String activeName)?
    onCharacterMismatch,
  }) => chatImporter.importChatPackage(
    bytes,
    onCharacterMismatch: onCharacterMismatch,
  );

  @visibleForTesting
  Completer<void>? get testImportHold => chatImporter.testImportHold;
  @visibleForTesting
  set testImportHold(Completer<void>? hold) =>
      chatImporter.testImportHold = hold;

  @visibleForTesting
  Map<String, dynamic> debugCaptureRealismStateForFpchat() =>
      chatImporter.debugCaptureRealismState();
}

extension ChatServiceTransferTestHooks on ChatService {
  @visibleForTesting
  Future<void> debugEnterSceneGuestSilent(CharacterCard guest) =>
      chatImporter.debugEnterSceneGuestSilent(guest);

  @visibleForTesting
  void debugSeedTranscriptForFpchat(List<ChatMessage> msgs) =>
      chatPackager.debugSeedTranscript(msgs);
}

extension ChatServiceEnhanceChats on ChatService {
  bool tryBeginMovingChats() => chatPackager.tryBeginMovingChats();

  void endMovingChats() => chatPackager.endMovingChats();

  Future<List<Uint8List>> exportChatPackagesOf(CharacterCard card) =>
      chatPackager.exportChatPackagesOf(card);

  Future<int> importChatPackagesOnto(
    CharacterCard card,
    List<Uint8List> packages, {
    void Function(int done, int total)? onProgress,
  }) => chatPackager.importChatPackagesOnto(
    card,
    packages,
    onProgress: onProgress,
  );

  Future<int> copyChatsForEnhance({
    required CharacterCard from,
    required CharacterCard to,
    void Function(int done, int total)? onProgress,
  }) => chatPackager.copyChatsForEnhance(
    from: from,
    to: to,
    onProgress: onProgress,
  );
}
