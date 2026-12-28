// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

Future<ArchiveSearchHit?> showArchiveSearchDialog(BuildContext context, ArchiveSearch archive) =>
    showWarmDialogOf<ArchiveSearchHit>(context, builder: (_) => ArchiveSearchDialog(archive: archive));

class ArchiveSearchDialog extends StatefulWidget {
  const ArchiveSearchDialog({super.key, required this.archive});
  final ArchiveSearch archive;

  @override
  State<ArchiveSearchDialog> createState() => _ArchiveSearchDialogState();
}

class _ArchiveSearchDialogState extends State<ArchiveSearchDialog> {
  final _query = TextEditingController();
  List<ArchiveSearchOwner> _owners = const [];
  ArchiveSearchOwner? _owner;
  List<ArchiveSearchHit> _hits = const [];
  int? _cursor;
  bool _loadingOwners = true;
  bool _searching = false;
  bool _searched = false;
  bool _exhausted = false;
  bool _cancelled = false;
  int _scanned = 0;
  String? _error;
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    _loadOwners();
  }

  Future<void> _loadOwners() async {
    try {
      final owners = await widget.archive.owners();
      if (!mounted) return;
      setState(() => _owners = owners);
    } catch (e) {
      debugPrint('Archive search filters failed: $e');
      if (mounted) {
        setState(() => _error = 'Could not load conversation filters. You can still search all chats.');
      }
    } finally {
      if (mounted) setState(() => _loadingOwners = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _clearResults() {
    _epoch++;
    _hits = const [];
    _cursor = null;
    _searching = false;
    _searched = false;
    _cancelled = false;
    _exhausted = false;
    _scanned = 0;
    _error = null;
  }

  bool get _canSearch => _query.text.trim().isNotEmpty && _query.text.trim().length <= archiveQueryLimit && !_searching;

  Future<void> _search({bool more = false}) async {
    if (!_canSearch || (more && _cursor == null)) return;
    final epoch = ++_epoch;
    final before = more ? _cursor : null;
    bool active() => mounted && epoch == _epoch;
    setState(() {
      _searching = true;
      _searched = true;
      _cancelled = false;
      _exhausted = false;
      _error = null;
      if (!more) {
        _hits = const [];
        _cursor = null;
        _scanned = 0;
      }
    });
    try {
      await widget.archive.scanPage(
        _query.text,
        ownerKind: _owner?.kind,
        ownerId: _owner?.id,
        before: before,
        isActive: active,
        onChunk: (page) {
          setState(() {
            _hits = [..._hits, ...page.hits];
            _cursor = page.nextCursor;
            _exhausted = _cursor == null;
            _scanned += page.scanned;
          });
        },
      );
    } catch (e) {
      debugPrint('Archive search failed: $e');
      if (active()) {
        setState(() => _error = 'Could not search saved chats. Try again.');
      }
    } finally {
      if (active()) setState(() => _searching = false);
    }
  }

  void _cancelSearch() => setState(() {
    _epoch++;
    _searching = false;
    _cancelled = true;
  });

  String get _emptyText {
    if (!_searched) return 'Enter a keyword or phrase to search saved chats.';
    if (_searching) return 'Searching saved messages…';
    if (_exhausted) return 'No matching messages.';
    if (_cancelled) return _cursor == null ? 'Search cancelled. Search again to restart.' : 'Search cancelled. Continue with Search older messages.';
    return 'Search stopped. Try again.';
  }

  String _label(ArchiveSearchOwner owner) {
    final duplicate = _owners.where((o) => o.name == owner.name && o.kind == owner.kind).length > 1;
    final kind = owner.kind == 'group' ? 'Group' : 'Character';
    return '${owner.name} · $kind${duplicate ? ' · ${owner.id.substring(math.max(0, owner.id.length - 8))}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final desired = _hits.isEmpty ? (_searching ? 280.0 : 230.0) : 220.0 + math.min(_hits.length, 4) * 92 + (_searching || _cursor != null ? 42 : 0);
    final height = math.min(desired, math.min(500.0, math.max(210.0, MediaQuery.sizeOf(context).height - 180)));
    final honey = AppColors.porchHoneyOf(context);
    return WarmDialog(
      title: 'Search chats',
      icon: Icons.manage_search,
      width: 680,
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      content: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: _query,
              decoration: const InputDecoration(labelText: 'Keyword or exact phrase', hintText: 'Search saved messages…'),
              onChanged: (_) => setState(_clearResults),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<ArchiveSearchOwner?>(
                    initialValue: _owner,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Conversation owner'),
                    items: [
                      const DropdownMenuItem<ArchiveSearchOwner?>(value: null, child: Text('All chats')),
                      for (final owner in _owners)
                        DropdownMenuItem(
                          value: owner,
                          child: Text(_label(owner), overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _loadingOwners
                        ? null
                        : (value) => setState(() {
                            _owner = value;
                            _clearResults();
                          }),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(onPressed: _canSearch ? _search : null, child: const Text('Search')),
              ],
            ),
            const SizedBox(height: 10),
            Text('Saved messages only · Case insensitive · Local archive', style: Theme.of(context).textTheme.bodySmall),
            if (_query.text.trim().length > archiveQueryLimit) const Text('Enter at most $archiveQueryLimit characters.'),
            if (_error != null) Text(_error!, style: TextStyle(color: StatusColors.dangerOf(context))),
            if (_searching) ...[
              Row(
                children: [
                  Expanded(child: Text('Searching… · $_scanned messages checked')),
                  TextButton(onPressed: _cancelSearch, child: const Text('Cancel')),
                ],
              ),
              const LinearProgressIndicator(semanticsLabel: 'Searching saved messages'),
            ],
            if (_cancelled && _hits.isNotEmpty) Text('Search cancelled · $_scanned messages checked'),
            const SizedBox(height: 8),
            if (_searched)
              Text(
                '${_hits.length} ${_hits.length == 1 ? 'message' : 'messages'} found${_exhausted ? '' : ' so far'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: _hits.isEmpty
                  ? Center(child: Text(_emptyText))
                  : ListView.separated(
                      itemCount: _hits.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final hit = _hits[i];
                        final group = hit.owner.kind == 'group';
                        final corners = AppCorners.of(context);
                        return Card(
                          margin: EdgeInsets.zero,
                          elevation: 0,
                          color: AppColors.surfaceContainerOf(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: corners.circular(10),
                            side: BorderSide(color: AppColors.borderOf(context)),
                          ),
                          child: ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(color: honey.withValues(alpha: 0.14), borderRadius: corners.circular(8)),
                              child: Icon(group ? Icons.groups_outlined : Icons.person_outline, color: honey, size: 22),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${hit.owner.name} · ${hit.sessionName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: honey.withValues(alpha: 0.14), borderRadius: corners.circular(6)),
                                  child: Text(
                                    group ? 'Group' : 'Character',
                                    style: TextStyle(color: AppColors.textPrimary(context), fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text.rich(
                              TextSpan(
                                style: TextStyle(color: AppColors.textPrimary(context)),
                                children: [
                                  TextSpan(text: '${hit.sessionDate} · ${hit.sender}: '),
                                  for (final part in archiveSnippetParts(hit.snippet, _query.text))
                                    TextSpan(
                                      text: part.text,
                                      style: part.matched
                                          ? TextStyle(backgroundColor: honey.withValues(alpha: 0.25), fontWeight: FontWeight.w600)
                                          : null,
                                    ),
                                ],
                              ),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _searching ? null : () => Navigator.of(context).pop(hit),
                          ),
                        );
                      },
                    ),
            ),
            if (_cursor != null && !_searching) OutlinedButton(onPressed: () => _search(more: true), child: const Text('Search older messages')),
          ],
        ),
      ),
    );
  }
}
