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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/pages/home/home_actions/home_actions.dart';
import 'package:front_porch_ai/ui/pages/home/library_import_picks.dart';

class HomeCardImport {
  HomeCardImport(this.context) : _bulk = HomeBulkImport(context);

  final BuildContext context;
  final HomeBulkImport _bulk;

  Future<void> pickCards() async {
    final files = await pickLibraryCards(context);
    if (files == null || !context.mounted) return;
    await importFiles(files);
  }

  Future<void> importFiles(List<File> files) async {
    if (files.isEmpty) return;

    if (files.length == 1) {
      final file = files.first;
      try {
        final groupService = GroupCardService();
        final groupCard = await groupService.readGroupCard(file.path);

        if (groupCard != null) {
          await importHomeGroupCard(context, file, groupCard);
          return;
        }

        final repo = Provider.of<CharacterRepository>(context, listen: false);
        final card = await importCharacterWithNameCollision(context, repo, file);
        if (context.mounted && card != null) {
          final tags = await TagDialog.show(context, card);
          if (tags != null && context.mounted) {
            card.tags = List.from(tags);
            await repo.updateCharacter(card);
          }
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Character imported successfully!')));
          }
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
        }
      }
      return;
    }

    await _bulk.importCards(files);
  }

  Future<void> pickByaf() async {
    final paths = await pickLibraryByafFiles(context);
    if (paths == null || !context.mounted) return;
    await importByafPaths(paths);
  }

  Future<void> importByafPaths(List<String> paths) async {
    if (paths.isEmpty) return;

    if (paths.length > 1) {
      await _runBulkByafImport(paths);
      return;
    }

    final filePath = paths.first;
    final byafService = ByafService();
    ByafImportPreview? preview;

    try {
      final parsed = await byafService.parseByaf(filePath);
      preview = parsed;

      if (!context.mounted) {
        deleteByafTempImages(parsed.galleryImagePaths);
        return;
      }

      final result2 = await showDialog<ByafImportResult>(
        context: context,
        builder: (context) => ByafImportDialog(preview: parsed),
      );

      if (result2 == null || !result2.confirmed || !context.mounted) {
        deleteByafTempImages(parsed.galleryImagePaths);
        return;
      }

      final personas = Provider.of<UserPersonaService>(context, listen: false);
      UserPersona? speaker;
      if (result2.importChatHistory && parsed.messages.isNotEmpty) {
        final card = byafService.toCharacterCard(parsed);
        final pickedId = await showPersonaPickerDialog(
          context,
          subject: card.name,
          recommendedId: recommendByafPersonaId(
            parsed.messages,
            personas.personas,
            defaultId: personas.defaultPersonaId,
          ),
        );
        if (pickedId == null || !context.mounted) {
          deleteByafTempImages(parsed.galleryImagePaths);
          return;
        }
        speaker = personas.personas.firstWhere((p) => p.id == pickedId, orElse: () => personas.defaultPersona);
      }

      final card = byafService.toCharacterCard(parsed);

      final storageService = Provider.of<StorageService>(context, listen: false);
      final pngPath = await byafService.saveCharacterPng(card, charactersDirPath: storageService.charactersDir.path);

      final v2Service = V2CardService();
      await v2Service.saveCardAsPng(card, pngPath, parsed.extractedImagePath);

      final repo = Provider.of<CharacterRepository>(context, listen: false);
      final priorIds = {for (final c in repo.charactersWithName(card.name)) c.dbId};
      final stableHit = repo.findByStableId(card.frontPorchExtensions?.stableId);
      if (stableHit?.dbId != null) priorIds.add(stableHit!.dbId);
      final importedCard = await importCharacterWithNameCollision(context, repo, File(pngPath));

      if (importedCard != null) {
        await applyByafGalleryLooks(
          repo: repo,
          imported: importedCard,
          galleryImagePaths: parsed.galleryImagePaths,
          importGalleryImages: result2.importGalleryImages,
          replaceExistingLooks: priorIds.contains(importedCard.dbId),
        );
        final genSettings = result2.applySettings ? byafService.toGenerationSettings(parsed) : null;
        final db = await AppDatabase.instance();
        await byafService.importSession(
          db,
          parsed,
          importedCard,
          includeMessages: result2.importChatHistory,
          genSettings: genSettings,
          persona: speaker,
        );
      } else {
        deleteByafTempImages(parsed.galleryImagePaths);
      }

      if (context.mounted && importedCard != null) {
        final chatCount = parsed.chats.where((c) => c.messages.isNotEmpty).length;
        final chatNote = !result2.importChatHistory || chatCount == 0
            ? ''
            : chatCount == 1
            ? ' with ${parsed.messages.length} chat messages'
            : ' with $chatCount chats (${parsed.messages.length} messages)';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Imported "${importedCard.name}" from Backyard AI$chatNote!')));
      }
    } catch (e) {
      if (preview != null) deleteByafTempImages(preview.galleryImagePaths);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to import .byaf: $e')));
      }
    }
  }

  Future<void> _runBulkByafImport(List<String> paths) async {
    final choice = await showHomeBulkByafConfirm(context, paths);

    if (choice == null || !context.mounted) return;
    final (:importChats, :applySettings) = choice;
    final asked = importChats ? await askHomeByafBatchPersona(context, paths) : (persona: null);
    if (asked == null || !context.mounted) return;

    await _bulk.runWithProgress(
      title: 'Import Backyard AI',
      totalCount: paths.length,
      runImport: ({required onProgress, required isCancelled}) => importHomeByafFiles(
        context,
        paths,
        importChats,
        applySettings: applySettings,
        onProgress: onProgress,
        isCancelled: isCancelled,
        persona: asked.persona,
      ),
    );
  }
}

void runHomeImportMenu(BuildContext context, String source) {
  switch (source) {
    case 'cards':
      HomeCardImport(context).pickCards();
      break;
    case 'folder':
      HomeBulkImport(context).importFolder();
      break;
    case 'byaf':
      HomeCardImport(context).pickByaf();
      break;
    case 'porch':
      importHomePorchFiles(context);
      break;
  }
}
