// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/pages/home/library_selection.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/widgets.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/character_card_grid/character_library_grid.dart';
import 'package:front_porch_ai/ui/widgets/library_view.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';

export 'package:front_porch_ai/ui/widgets/library_view.dart' show SearchScope;

enum FolderDialogAction { create, rename, delete }

const Duration kFolderDragHoldDelay = Duration(milliseconds: 250);

class CharacterCardGrid extends StatelessWidget {
  const CharacterCardGrid({
    super.key,
    required this.searchQuery,
    this.onSearchChats,
    this.cardTypeFilter,
    this.onCardTypeFilterChanged,
    required this.searchScope,
    required this.activeFolderId,
    required this.sortMode,
    required this.lastActivityCache,
    required this.messageCountCache,
    required this.gridScale,
    required this.isSelecting,
    required this.isOrganizing,
    required this.selectedCharacterIds,
    required this.selectedGroupIds,
    required this.searchController,
    required this.gridScrollController,
    required this.repo,
    required this.folderService,
    required this.groupRepo,
    required this.modeToggle,
    required this.onTapCharacter,
    required this.onTapGroup,
    required this.onToggleSelect,
    required this.onToggleSelectGroup,
    this.onToggleSelectMode,
    this.onToggleOrganizeMode,
    required this.onContextMenuAction,
    required this.onImport,
    required this.onAcceptFolderDrop,
    required this.onFolderDialogAction,
    required this.onFolderTap,
    required this.onFolderNavigateBack,
    required this.onFolderJump,
    required this.onCancelSelection,
    required this.onDeleteSelected,
    required this.onMoveToFolder,
    this.onExportSelected,
    this.onChangeType,
    required this.onSortChanged,
    required this.onGridScaleChanged,
    this.onGridScaleChangeEnd,
    required this.onSearchScopeChanged,
    required this.onSearchQueryChanged,
    required this.onResolveCharImage,
    required this.onDeleteGroup,
    required this.onAfterNavigateBack,
    this.onGroupContextMenuAction,
    this.onSelectAll,
    this.onSelectNone,
    this.selection,
    this.onDropOnLevel,
  });

  final String searchQuery;
  final VoidCallback? onSearchChats;
  final CardMode? cardTypeFilter;
  final ValueChanged<CardMode?>? onCardTypeFilterChanged;
  final SearchScope searchScope;
  final String? activeFolderId;
  final String sortMode;
  final Map<String, DateTime> lastActivityCache;
  final Map<String, int> messageCountCache;
  final double gridScale;
  final bool isSelecting;
  final bool isOrganizing;
  final Set<String> selectedCharacterIds;
  final Set<String> selectedGroupIds;
  final TextEditingController searchController;
  final ScrollController gridScrollController;
  final CharacterRepository repo;
  final FolderService folderService;
  final GroupChatRepository groupRepo;
  final Widget modeToggle;

  final Future<void> Function(CharacterCard character) onTapCharacter;
  final Future<void> Function(GroupChat group) onTapGroup;
  final void Function(CharacterCard character) onToggleSelect;
  final void Function(GroupChat group) onToggleSelectGroup;
  final VoidCallback? onToggleSelectMode;
  final VoidCallback? onToggleOrganizeMode;
  final void Function(String action, CharacterCard character) onContextMenuAction;
  final void Function(String source) onImport;

  final void Function(Object item, CharacterFolder folder) onAcceptFolderDrop;
  final void Function(FolderDialogAction action, {CharacterFolder? folder, String? parentId}) onFolderDialogAction;
  final void Function(CharacterFolder folder) onFolderTap;
  final VoidCallback onFolderNavigateBack;

  final void Function(String? folderId) onFolderJump;
  final VoidCallback onCancelSelection;
  final void Function(Set<String> selectedIds) onDeleteSelected;
  final void Function(Set<String> selectedIds) onMoveToFolder;

  final void Function(Set<String> selectedIds)? onExportSelected;
  final VoidCallback? onChangeType;
  final void Function(String mode) onSortChanged;
  final void Function(double scale) onGridScaleChanged;
  final void Function(double scale)? onGridScaleChangeEnd;
  final void Function(SearchScope scope) onSearchScopeChanged;
  final void Function(String query) onSearchQueryChanged;
  final File Function(CharacterCard card) onResolveCharImage;
  final void Function(GroupChat group) onDeleteGroup;
  final VoidCallback onAfterNavigateBack;

  final void Function(String action, GroupChat group)? onGroupContextMenuAction;

  final void Function(Set<String> characterIds, Set<String> groupIds)? onSelectAll;

  final VoidCallback? onSelectNone;

  final LibrarySelection? selection;

  final void Function(Object item, String? folderId)? onDropOnLevel;

  LibraryView _view() => libraryViewOf(
    characters: repo.characters,
    groups: groupRepo.groups,
    folders: folderService,
    activeFolderId: activeFolderId,
    query: searchQuery,
    cardTypeFilter: cardTypeFilter,
    scope: searchScope,
    sortMode: sortMode,
    lastActivity: lastActivityCache,
    messageCount: messageCountCache,
  );

  @override
  Widget build(BuildContext context) {
    final view = _view();
    final picks = tallySelection(
      view,
      characterIds: selectedCharacterIds,
      groupIds: selectedGroupIds,
      library: repo.characters,
      groupLibrary: groupRepo.groups,
    );
    final selectedCount = picks.total;
    final picking = isSelecting || isOrganizing;
    final selectAll = onSelectAll;
    final addShown = selectAll == null ? null : () => selectAll(view.characterIds, view.groupIds);
    final moreToAdd = !selectedCharacterIds.containsAll(view.characterIds) || !selectedGroupIds.containsAll(view.groupIds);

    return Column(
      children: [
        HomeGridToolbar(
          isSelecting: isSelecting,
          isOrganizing: isOrganizing,
          activeFolderId: activeFolderId,
          selectedCount: selectedCount,
          hiddenSelectedCount: picks.hidden,
          selectionActions: addShown == null && onSelectNone == null
              ? null
              : LibrarySelectionActions(selectAll: moreToAdd ? addShown : null, selectNone: selectedCount > 0 ? onSelectNone : null),
          liveDrag: (selection?.dragCount ?? 0) > 0,
          onDropOnLevel: onDropOnLevel,
          sortMode: sortMode,
          gridScale: gridScale,
          modeToggle: modeToggle,
          repo: repo,
          folderService: folderService,
          onCancelSelection: onCancelSelection,
          onFolderNavigateBack: onFolderNavigateBack,
          onFolderJump: onFolderJump,
          onSortChanged: onSortChanged,
          onGridScaleChanged: onGridScaleChanged,
          onGridScaleChangeEnd: onGridScaleChangeEnd,
          onToggleSelectMode: onToggleSelectMode,
          onToggleOrganizeMode: onToggleOrganizeMode,
          onFolderDialogAction: onFolderDialogAction,
          onImport: onImport,
        ),
        HomeGridSearchBar(
          searchController: searchController,
          onSearchChats: onSearchChats,
          searchQuery: searchQuery,
          searchScope: searchScope,
          cardTypeFilter: cardTypeFilter,
          onCardTypeFilterChanged: onCardTypeFilterChanged,
          activeFolderId: activeFolderId,
          onSearchScopeChanged: onSearchScopeChanged,
          onSearchQueryChanged: onSearchQueryChanged,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: LibraryGridKeys(
            selecting: picking,
            onSelectAll: addShown,
            onEscape: selection != null && (picking || selection!.dragCount > 0) ? selection!.escape : (picking ? onCancelSelection : null),
            child: CharacterLibraryGrid(
              view: view,
              searchQuery: searchQuery,
              cardTypeFilter: cardTypeFilter,
              activeFolderId: activeFolderId,
              messageCountCache: messageCountCache,
              gridScale: gridScale,
              isSelecting: isSelecting,
              isOrganizing: isOrganizing,
              selectedCharacterIds: selectedCharacterIds,
              selectedGroupIds: selectedGroupIds,
              gridScrollController: gridScrollController,
              groupRepo: groupRepo,
              imageCacheEpoch: repo.coverEpoch,
              selection: selection,
              onTapCharacter: onTapCharacter,
              onTapGroup: onTapGroup,
              onToggleSelect: onToggleSelect,
              onToggleSelectGroup: onToggleSelectGroup,
              onContextMenuAction: onContextMenuAction,
              onGroupContextMenuAction: onGroupContextMenuAction,
              onAcceptFolderDrop: onAcceptFolderDrop,
              onFolderDialogAction: onFolderDialogAction,
              onFolderTap: onFolderTap,
              onResolveCharImage: onResolveCharImage,
            ),
          ),
        ),
        if (isSelecting && selectedCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerOf(context),
              border: Border(top: BorderSide(color: AppColors.borderOf(context))),
              boxShadow: [BoxShadow(color: InkColors.dim(AppColors.isLight(context) ? 0.1 : 0.3), blurRadius: 8, offset: const Offset(0, -2))],
            ),
            child: Row(
              children: [
                Icon(Icons.checklist, color: AppColors.porchHoneyOf(context).withValues(alpha: 0.8)),
                const SizedBox(width: 12),
                Text(picks.label, style: TextStyle(color: AppColors.textSecondary(context), fontSize: 14)),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    runSpacing: 8,
                    spacing: 8,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        onPressed: onCancelSelection,
                        child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary(context))),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => onMoveToFolder(selectedCharacterIds),
                        icon: const Icon(Icons.drive_file_move, size: 18),
                        label: const Text('Move to Folder'),
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.porchAmberOf(context), foregroundColor: AppColors.onAccentOf(context)),
                      ),
                      if (onChangeType != null)
                        OutlinedButton.icon(
                          onPressed: onChangeType,
                          icon: const Icon(Icons.swap_horiz, size: 18),
                          label: const Text('Change type'),
                          style: OutlinedButton.styleFrom(foregroundColor: AppColors.formAccentOf(context)),
                        ),
                      if (onExportSelected != null)
                        OutlinedButton.icon(
                          onPressed: () => onExportSelected!(selectedCharacterIds),
                          icon: const Icon(Icons.ios_share, size: 18),
                          label: const Text('Export'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.porchHoneyOf(context),
                            side: BorderSide(color: AppColors.porchHoneyOf(context)),
                          ),
                        ),
                      ElevatedButton.icon(
                        onPressed: () => onDeleteSelected(selectedCharacterIds),
                        icon: const Icon(Icons.delete_forever, size: 18),
                        label: Text('Delete $selectedCount Selected'),
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.negativeAccentOf(context), foregroundColor: AppColors.userText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (isOrganizing && selectedCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerOf(context),
              border: Border(top: BorderSide(color: AppColors.borderOf(context))),
              boxShadow: [BoxShadow(color: InkColors.dim(AppColors.isLight(context) ? 0.1 : 0.3), blurRadius: 8, offset: const Offset(0, -2))],
            ),
            child: Row(
              children: [
                Icon(Icons.drive_file_move, color: AppColors.formAccentOf(context).withValues(alpha: 0.7)),
                const SizedBox(width: 12),
                Text(picks.label, style: TextStyle(color: AppColors.textSecondary(context), fontSize: 14)),
                const Spacer(),
                TextButton(
                  onPressed: onCancelSelection,
                  child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary(context))),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: selectedCount > 0 ? () => onMoveToFolder(selectedCharacterIds) : null,
                  icon: const Icon(Icons.drive_file_move, size: 18),
                  label: const Text('Move to Folder'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.formAccentOf(context),
                    foregroundColor: AppColors.onAccentOf(context),
                    disabledBackgroundColor: InkColors.disabledFillOf(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
