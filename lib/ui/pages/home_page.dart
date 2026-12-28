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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/ui/pages/home/cards/library_drag_payload.dart';
import 'package:front_porch_ai/ui/pages/home/dialogs/archive_search_dialog.dart';
import 'package:front_porch_ai/ui/pages/home/home_actions/home_actions.dart';
import 'package:front_porch_ai/ui/pages/home/home_drop_zone.dart';
import 'package:front_porch_ai/ui/pages/home/home_page_chrome.dart';
import 'package:front_porch_ai/ui/pages/home/library_selection.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/home_mode_toggle.dart';
import 'package:front_porch_ai/ui/pages/story_home_view.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';
import 'package:front_porch_ai/ui/waifu/waifu.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _searchQuery = '';
  CardMode? _cardTypeFilter;
  String? _activeFolderId; // null = top level view
  SearchScope _topSearchScope = SearchScope.allCharacters;
  SearchScope _folderSearchScope = SearchScope.currentFolder;
  SearchScope get _searchScope => _activeFolderId == null ? _topSearchScope : _folderSearchScope;
  final _searchController = TextEditingController();

  final LibrarySelection _selection = LibrarySelection();

  String _sortMode = 'name';
  final Map<String, DateTime> _lastActivityCache = {};
  final Map<String, int> _messageCountCache = {};

  double _gridScale = 300.0;

  HomeMode _homeMode = HomeMode.chats;

  late final HomeChatOpener _chats;

  final ScrollController _gridScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _chats = HomeChatOpener(context: context, isMounted: () => mounted, onChatClosed: _refreshLastActivityCache);
    final storage = Provider.of<StorageService>(context, listen: false);
    _readViewPrefs(storage);
    storage.initialized.then((_) {
      if (!mounted) return;
      setState(() => _readViewPrefs(storage));
    });
    _selection.addListener(_onSelectionChanged);
    Future.microtask(() => _refreshLastActivityCache());
    WidgetsBinding.instance.addPostFrameCallback((_) => _chats.maybeOpenChatFromEnv());
  }

  void _readViewPrefs(StorageService storage) {
    final prefs = storage.uiSettings;
    final scopes = SearchScope.values.asNameMap();
    _sortMode = prefs.sortMode;
    _gridScale = prefs.gridScale;
    _topSearchScope = scopes[prefs.topSearchScope] ?? SearchScope.allCharacters;
    _folderSearchScope = scopes[prefs.folderSearchScope] ?? SearchScope.currentFolder;
  }

  KoboldService? _koboldListened;
  CharacterRepository? _charRepoListened;
  AppState? _appStateListened;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      final kobold = Provider.of<KoboldService>(context, listen: false);
      _koboldListened?.removeListener(_onKoboldUpdate);
      kobold.removeListener(_onKoboldUpdate);
      kobold.addListener(_onKoboldUpdate);
      _koboldListened = kobold;
    } catch (_) {
      /* no-op */
    }
    try {
      final charRepo = Provider.of<CharacterRepository>(context, listen: false);
      _charRepoListened?.removeListener(_onCharactersChanged);
      charRepo.removeListener(_onCharactersChanged);
      charRepo.addListener(_onCharactersChanged);
      _charRepoListened = charRepo;
    } catch (_) {
      /* no-op */
    }
    try {
      final appState = Provider.of<AppState>(context, listen: false);
      _lastHomeResetTick ??= appState.homeResetTick;
      _appStateListened?.removeListener(_onAppStateChanged);
      appState.removeListener(_onAppStateChanged);
      appState.addListener(_onAppStateChanged);
      _appStateListened = appState;
    } catch (_) {
      /* no-op */
    }
  }

  int? _lastHomeResetTick;

  Timer? _activityRefreshDebounce;

  @override
  void dispose() {
    _activityRefreshDebounce?.cancel();
    _selection
      ..removeListener(_onSelectionChanged)
      ..dispose();
    _searchController.dispose();
    _gridScrollController.dispose();
    _koboldListened?.removeListener(_onKoboldUpdate);
    _charRepoListened?.removeListener(_onCharactersChanged);
    _appStateListened?.removeListener(_onAppStateChanged);
    _appStateListened?.setSidebarHidden(false, notify: false);
    super.dispose();
  }

  Widget _buildModeToggle() {
    return HomeModeToggle(
      showStories: _homeMode == HomeMode.stories,
      showWaifu: _homeMode == HomeMode.waifu,
      studio: _homeMode == HomeMode.stories,
      onShowChats: () => _setHomeMode(HomeMode.chats),
      onShowStories: () => _setHomeMode(HomeMode.stories),
      onShowWaifu: () => _setHomeMode(HomeMode.waifu),
    );
  }

  void _setHomeMode(HomeMode mode) {
    setState(() => _homeMode = mode);
    Provider.of<AppState>(context, listen: false).setSidebarHidden(mode != HomeMode.chats);
  }

  void _onAppStateChanged() {
    if (!mounted) return;
    try {
      final appState = Provider.of<AppState>(context, listen: false);
      if (appState.homeResetTick != _lastHomeResetTick) {
        _lastHomeResetTick = appState.homeResetTick;
        setState(() => _activeFolderId = null);
      }
    } catch (_) {
      /* no-op */
    }
  }

  void _onCharactersChanged() {
    if (!mounted) return;
    _activityRefreshDebounce?.cancel();
    _activityRefreshDebounce = Timer(const Duration(milliseconds: 250), () {
      _activityRefreshDebounce = null;
      if (mounted) _refreshLastActivityCache();
    });
    _chats.maybeOpenChatFromEnv();
  }

  void _onKoboldUpdate() {
    if (!mounted || !TickerMode.getValuesNotifier(context).value.enabled) {
      return;
    }
    setState(() {}); // Rebuild to update status bar
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshLastActivityCache() async {
    try {
      final db = await AppDatabase.instance();
      final charRepo = Provider.of<CharacterRepository>(context, listen: false);
      final activity = await loadHomeLibraryActivity(db, charRepo);
      if (mounted) {
        setState(() {
          _lastActivityCache
            ..clear()
            ..addAll(activity.lastActivity);
          _messageCountCache
            ..clear()
            ..addAll(activity.messageCounts);
        });
      }
    } catch (e) {
      debugPrint('Error refreshing activity cache: $e');
      if (mounted) setState(() {});
    }
  }

  Future<void> _handleDropOnLevel(Object item, String? folderId) async {
    final moved = await _selection.drop(
      item,
      folderId,
      folders: Provider.of<FolderService>(context, listen: false),
      library: Provider.of<CharacterRepository>(context, listen: false).characters,
    );
    if (moved != null && item is LibraryDragPayload && mounted) {
      snackHomeMoved(context, moved, folderId);
    }
  }

  void _leaveDeletedFolder(CharacterFolder folder) {
    if (_activeFolderId != folder.id) return;
    setState(() => _activeFolderId = folder.parentId);
  }

  void _handleFolderNavigateBack() {
    final folderService = Provider.of<FolderService>(context, listen: false);
    final current = folderService.folders.where((f) => f.id == _activeFolderId).firstOrNull;
    setState(() => _activeFolderId = current?.parentId);
  }

  SelectionTally _selectionTally() => tallyHomeSelection(
    context,
    _selection,
    activeFolderId: _activeFolderId,
    query: _searchQuery,
    scope: _searchScope,
    sortMode: _sortMode,
    cardTypeFilter: _cardTypeFilter,
  );

  void _handleSortChanged(String mode) {
    setState(() => _sortMode = mode);
    Provider.of<StorageService>(context, listen: false).uiSettings.setSortMode(mode);
  }

  void _handleSearchScopeChanged(SearchScope scope) {
    final prefs = Provider.of<StorageService>(context, listen: false).uiSettings;
    if (_activeFolderId == null) {
      setState(() => _topSearchScope = scope);
      prefs.setTopSearchScope(scope.name);
    } else {
      setState(() => _folderSearchScope = scope);
      prefs.setFolderSearchScope(scope.name);
    }
  }

  Future<void> _openArchiveSearch() async {
    try {
      final archive = ArchiveSearch(await AppDatabase.instance());
      if (!mounted) return;
      final hit = await showArchiveSearchDialog(context, archive);
      if (hit != null && mounted) await _chats.openArchiveHit(archive, hit);
    } catch (e) {
      debugPrint('Could not open archive search: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open saved chat search.')));
    }
  }

  Widget _wrapChatsWithDrop(BuildContext context, Widget child) {
    return HomeDropZone(
      onDrop: (sources) => HomeDropImport(context, importPorchPaths: (paths) => importHomePorchPaths(this.context, paths)).importDroppedFiles(sources),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    TickerMode.valuesOf(context); // see _onKoboldUpdate
    return Consumer3<CharacterRepository, FolderService, GroupChatRepository>(
      builder: (context, repo, folderService, groupRepo, child) {
        if (repo.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (_homeMode != HomeMode.chats) {
          final stories = _homeMode == HomeMode.stories;
          final bar = HomeModeToggleBar(toggle: _buildModeToggle());
          return HomeStatusFrame(
            content: Column(
              children: [
                if (stories) ColoredBox(color: StudioColors.sideOf(context), child: bar) else bar,
                Expanded(child: stories ? const StoryHomeView() : const WaifuHomeView()),
              ],
            ),
          );
        }

        if (repo.characters.isEmpty && groupRepo.groups.isEmpty) {
          return _wrapChatsWithDrop(
            context,
            Column(
              children: [
                HomeModeToggleBar(toggle: _buildModeToggle()),
                TextButton.icon(onPressed: _openArchiveSearch, icon: const Icon(Icons.manage_search), label: const Text('Search chats')),
                Expanded(
                  child: HomeEmptyLibrary(
                    onImportCards: () => HomeCardImport(context).pickCards(),
                    onBulkImport: () => HomeBulkImport(context).importFolder(),
                    onImportByaf: () => HomeCardImport(context).pickByaf(),
                  ),
                ),
              ],
            ),
          );
        }

        return _wrapChatsWithDrop(
          context,
          HomeStatusFrame(
            content: CharacterCardGrid(
              searchQuery: _searchQuery,
              onSearchChats: _openArchiveSearch,
              cardTypeFilter: _cardTypeFilter,
              onCardTypeFilterChanged: (value) => setState(() => _cardTypeFilter = value),
              searchScope: _searchScope,
              activeFolderId: _activeFolderId,
              sortMode: _sortMode,
              lastActivityCache: _lastActivityCache,
              messageCountCache: _messageCountCache,
              gridScale: _gridScale,
              isSelecting: _selection.isSelecting,
              isOrganizing: _selection.isOrganizing,
              selectedCharacterIds: _selection.characterIds,
              selectedGroupIds: _selection.groupIds,
              searchController: _searchController,
              gridScrollController: _gridScrollController,
              repo: repo,
              folderService: folderService,
              groupRepo: groupRepo,
              modeToggle: _buildModeToggle(),
              onTapCharacter: _chats.tapCharacter,
              onTapGroup: _chats.tapGroup,
              onToggleSelect: (c) => _selection.toggle(c.stableGroupId, group: false),
              onToggleSelectGroup: (g) => _selection.toggle(g.id, group: true),
              onToggleSelectMode: _selection.toggleSelectMode,
              onToggleOrganizeMode: _selection.toggleOrganizeMode,
              onContextMenuAction: (action, character) =>
                  runHomeCharacterMenuAction(this.context, action, character, chats: _chats, activeFolderId: _activeFolderId),
              onImport: (source) => runHomeImportMenu(this.context, source),
              onAcceptFolderDrop: (item, folder) => _handleDropOnLevel(item, folder.id),
              onFolderDialogAction: (action, {folder, parentId}) =>
                  runHomeFolderDialogAction(this.context, action, folder: folder, parentId: parentId, onLeaveFolder: _leaveDeletedFolder),
              onFolderTap: (folder) => setState(() => _activeFolderId = folder.id),
              onFolderNavigateBack: _handleFolderNavigateBack,
              onFolderJump: (id) => setState(() => _activeFolderId = id),
              onCancelSelection: _selection.cancel,
              onDeleteSelected: (ids) => massDeleteHomeSelection(
                this.context,
                ids,
                groupIds: _selection.groupIds,
                hiddenCount: () => _selectionTally().hidden,
                onDeleted: _selection.cancel,
              ),
              onMoveToFolder: (_) => showHomeMoveSelectionDialog(this.context, picks: _selectionTally(), selection: _selection),
              onChangeType: () => changeHomeCardType(this.context, _selection, hidden: _selectionTally().hidden),
              onExportSelected: (ids) => exportHomeSelectionPorch(this.context, ids, groupsLeftOut: _selection.groupIds.isNotEmpty, onSaved: _selection.cancel),
              onSortChanged: _handleSortChanged,
              onGridScaleChanged: (scale) => setState(() => _gridScale = scale),
              onGridScaleChangeEnd: (scale) => Provider.of<StorageService>(this.context, listen: false).uiSettings.setGridScale(scale),
              onSearchScopeChanged: _handleSearchScopeChanged,
              onSearchQueryChanged: (query) => setState(() => _searchQuery = query),
              onResolveCharImage: (c) => resolveHomeCardImage(this.context, c),
              onDeleteGroup: (group) => confirmDeleteHomeGroup(this.context, group),
              onAfterNavigateBack: _refreshLastActivityCache,
              onGroupContextMenuAction: (action, group) => runHomeGroupMenuAction(this.context, action, group, chats: _chats, activeFolderId: _activeFolderId),
              onSelectAll: _selection.selectAll,
              onSelectNone: _selection.selectNone,
              selection: _selection,
              onDropOnLevel: _handleDropOnLevel,
            ),
          ),
        );
      },
    );
  }
}
