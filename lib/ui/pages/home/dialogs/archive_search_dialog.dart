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
    _error = null;
  }

  bool get _canSearch => _query.text.trim().isNotEmpty && _query.text.trim().length <= archiveQueryLimit && !_searching;

  Future<void> _search({bool more = false}) async {
    if (!_canSearch || (more && _cursor == null)) return;
    final epoch = ++_epoch;
    final before = more ? _cursor : null;
    setState(() {
      _searching = true;
      _error = null;
      if (!more) {
        _hits = const [];
        _cursor = null;
      }
    });
    try {
      final page = await widget.archive.search(_query.text, ownerKind: _owner?.kind, ownerId: _owner?.id, before: before);
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _hits = [..._hits, ...page.hits];
        _cursor = page.nextCursor;
        _searched = true;
      });
    } catch (e) {
      debugPrint('Archive search failed: $e');
      if (mounted && epoch == _epoch) {
        setState(() => _error = 'Could not search saved chats. Try again.');
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _searching = false);
    }
  }

  String _label(ArchiveSearchOwner owner) {
    final duplicate = _owners.where((o) => o.name == owner.name && o.kind == owner.kind).length > 1;
    final kind = owner.kind == 'group' ? 'Group' : 'Character';
    return '${owner.name} · $kind${duplicate ? ' · ${owner.id.substring(math.max(0, owner.id.length - 8))}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final height = math.min(500.0, math.max(210.0, MediaQuery.sizeOf(context).height - 180));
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
            if (_searching) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            if (_searched) Text('${_hits.length} ${_hits.length == 1 ? 'message' : 'messages'} found${_cursor == null ? '' : ' so far'}'),
            Expanded(
              child: _hits.isEmpty
                  ? Center(
                      child: Text(
                        _searched
                            ? (_cursor == null ? 'No matching messages.' : 'No matches in this batch. Search older messages.')
                            : 'Enter a keyword or phrase to search saved chats.',
                      ),
                    )
                  : ListView.separated(
                      itemCount: _hits.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final hit = _hits[i];
                        return ListTile(
                          title: Text('${hit.owner.name} · ${hit.sessionName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${hit.sessionDate} · ${hit.sender}: ${hit.snippet}', maxLines: 4, overflow: TextOverflow.ellipsis),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).pop(hit),
                        );
                      },
                    ),
            ),
            if (_cursor != null) OutlinedButton(onPressed: _searching ? null : () => _search(more: true), child: const Text('Search older messages')),
          ],
        ),
      ),
    );
  }
}
