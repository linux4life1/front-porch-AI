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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/library_view.dart' show SearchScope;

class HomeGridSearchBar extends StatelessWidget {
  const HomeGridSearchBar({
    super.key,
    required this.searchController,
    this.onSearchChats,
    required this.searchQuery,
    this.cardTypeFilter,
    this.onCardTypeFilterChanged,
    required this.searchScope,
    required this.activeFolderId,
    required this.onSearchScopeChanged,
    required this.onSearchQueryChanged,
  });

  final TextEditingController searchController;
  final VoidCallback? onSearchChats;
  final String searchQuery;
  final CardMode? cardTypeFilter;
  final ValueChanged<CardMode?>? onCardTypeFilterChanged;
  final SearchScope searchScope;
  final String? activeFolderId;
  final void Function(SearchScope scope) onSearchScopeChanged;
  final void Function(String query) onSearchQueryChanged;

  bool get _everywhere => searchScope == SearchScope.allCharacters || (activeFolderId == null && searchScope == SearchScope.folderRecursive);

  PopupMenuItem<SearchScope> _scopeItem(BuildContext context, SearchScope value, IconData icon, String label, {required bool selected, required Color accent}) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: selected ? accent : AppColors.iconSecondary(context)),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: selected ? accent : AppColors.textSecondary(context), fontSize: 13)),
        ],
      ),
    );
  }

  List<PopupMenuEntry<SearchScope>> _scopeItems(BuildContext context) {
    final honey = AppColors.porchHoneyOf(context);
    final amber = AppColors.porchAmberOf(context);
    if (activeFolderId == null) {
      return [
        _scopeItem(context, SearchScope.allCharacters, Icons.search, 'Everywhere', selected: _everywhere, accent: honey),
        _scopeItem(context, SearchScope.currentFolder, Icons.folder, 'Top level only', selected: !_everywhere, accent: amber),
      ];
    }
    return [
      _scopeItem(context, SearchScope.currentFolder, Icons.folder, 'This Folder Only', selected: searchScope == SearchScope.currentFolder, accent: amber),
      _scopeItem(
        context,
        SearchScope.folderRecursive,
        Icons.snippet_folder,
        'Folder & Subfolders',
        selected: searchScope == SearchScope.folderRecursive,
        accent: amber,
      ),
      _scopeItem(context, SearchScope.allCharacters, Icons.search, 'All Characters', selected: searchScope == SearchScope.allCharacters, accent: honey),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
        controller: searchController,
        style: TextStyle(color: AppColors.textPrimary(context)),
        decoration: InputDecoration(
          hintText: activeFolderId != null && !_everywhere ? 'Search this folder...' : 'Search by name or tag...',
          hintStyle: TextStyle(color: AppColors.textTertiary(context)),
          prefixIcon: PopupMenuButton<SearchScope>(
            icon: Icon(
              _everywhere ? Icons.search : Icons.folder_open,
              color: _everywhere ? AppColors.porchHoneyOf(context) : AppColors.porchAmberOf(context),
              size: 20,
            ),
            tooltip: 'Search scope',
            color: AppColors.surfaceContainerOf(context),
            onSelected: onSearchScopeChanged,
            itemBuilder: _scopeItems,
          ),
          suffixIcon: searchQuery.isEmpty && onCardTypeFilterChanged == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (searchQuery.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(Icons.clear, color: AppColors.iconSecondary(context)),
                        onPressed: () {
                          searchController.clear();
                          onSearchQueryChanged('');
                        },
                      ),
                    if (onCardTypeFilterChanged != null)
                      PopupMenuButton<String>(
                        tooltip: 'Filter by card type',
                        initialValue: cardTypeFilter?.name ?? 'all',
                        color: AppColors.surfaceContainerOf(context),
                        onSelected: (value) => onCardTypeFilterChanged!(CardMode.values.asNameMap()[value]),
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'all', child: Text('All types')),
                          for (final type in CardMode.values) PopupMenuItem(value: type.name, child: Text(type.label)),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.filter_list,
                                size: 18,
                                color: cardTypeFilter == null ? AppColors.iconSecondary(context) : AppColors.porchHoneyOf(context),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                cardTypeFilter == CardMode.unsupported ? 'Unsupported' : cardTypeFilter?.label ?? 'All types',
                                style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
          filled: true,
          fillColor: ThemeChrome.isEmbossed(context) ? AppColors.cardOf(context) : AppColors.surfaceContainerOf(context),
          border: ThemeChrome.isEmbossed(context) ? ThemeChrome.fieldBorder(context) : OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          enabledBorder: ThemeChrome.isEmbossed(context) ? ThemeChrome.fieldBorder(context) : null,
          focusedBorder: ThemeChrome.isEmbossed(context) ? ThemeChrome.fieldBorder(context, focused: true) : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onChanged: onSearchQueryChanged,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Row(
        children: [
          Expanded(child: field),
          if (onSearchChats != null) ...[
            const SizedBox(width: 8),
            TextButton.icon(onPressed: onSearchChats, icon: const Icon(Icons.manage_search), label: const Text('Search chats')),
          ],
        ],
      ),
    );
  }
}
