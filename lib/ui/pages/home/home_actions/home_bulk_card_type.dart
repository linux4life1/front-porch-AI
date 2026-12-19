// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/bulk_card_type.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';
import 'package:front_porch_ai/utils/character_id.dart';

import '../library_selection.dart';

Future<void> changeHomeCardType(BuildContext context, LibrarySelection selection, {required int hidden}) async {
  final repo = context.read<CharacterRepository>();
  final storage = context.read<StorageService>();
  final chat = context.read<ChatService>();
  final ids = selection.characterIds.toSet();
  final groups = selection.groupIds.toSet();
  final cards = repo.characters.where((card) => ids.contains(card.stableGroupId)).toList();

  Future<Widget> prepare() async {
    final db = await AppDatabase.instance();
    final targets = <CardTarget>{
      for (final card in cards)
        if (card.dbId != null) (id: card.dbId!, groupId: null),
    };
    if (targets.length != ids.length || cards.length != ids.length) throw StateError('The selection has changed.');
    for (final groupId in groups) {
      final members = await db.getGroupMembers(groupId);
      if (members.isEmpty) throw StateError('No members found for $groupId.');
      targets.addAll(members.map((member) => (id: member.id, groupId: groupId)));
    }
    final service = BulkCardType(db, storage, repo, chat);
    return BulkCardTypeDialog(
      cards: ids.length,
      members: targets.length - ids.length,
      hidden: hidden,
      apply: (type, progress) => service.apply(targets, type, onProgress: progress),
      onComplete: () {
        if (context.mounted) selection.cancel();
      },
    );
  }

  Future<Widget>? dialog;
  await showWarmDialogOf<void>(
    context,
    barrierDismissible: false,
    builder: (ctx) => FutureBuilder(
      future: dialog ??= prepare(),
      builder: (_, snapshot) =>
          snapshot.data ??
          WarmDialog(
            title: 'Change card type',
            content: snapshot.hasError
                ? const WarmDialogText('Could not load the selection. Refresh the library and try again.')
                : const LinearProgressIndicator(),
            actions: [warmDialogCancel(ctx)],
          ),
    ),
  );
}

class BulkCardTypeDialog extends StatefulWidget {
  const BulkCardTypeDialog({super.key, required this.cards, required this.members, required this.hidden, required this.apply, required this.onComplete});

  final int cards;
  final int members;
  final int hidden;
  final Future<List<TypeChangeResult>> Function(CardMode, ValueChanged<int>) apply;
  final VoidCallback onComplete;

  @override
  State<BulkCardTypeDialog> createState() => _BulkCardTypeDialogState();
}

class _BulkCardTypeDialogState extends State<BulkCardTypeDialog> {
  CardMode? _type;
  int? _progress;
  String? _summary;
  final _issues = <String>[];

  Future<void> _apply() async {
    final type = _type;
    if (type == null || _progress != null || _summary != null) return;
    setState(() => _progress = 0);
    try {
      final results = await widget.apply(type, (done) {
        if (mounted) setState(() => _progress = done);
      });
      if (!mounted) return;
      final changed = results.where((r) => r.status == TypeChange.changed).length;
      final unchanged = results.where((r) => r.status == TypeChange.unchanged).length;
      for (final result in results) {
        if (result.status == TypeChange.unsupported) _issues.add('${result.name} — unsupported type or instructions');
        if (result.status == TypeChange.failed) _issues.add('${result.name} — could not read or save');
      }
      _summary = '$changed changed to ${type.label} · $unchanged already ${type.label} · ${_issues.length} skipped';
      if (_issues.isEmpty) widget.onComplete();
    } catch (error) {
      debugPrint('[Card type] $error');
      _summary = 'Could not finish. Check the selected cards and try again.';
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.cards + widget.members;
    final scope = [
      if (widget.cards > 0) '${widget.cards} library ${widget.cards == 1 ? 'card' : 'cards'}',
      if (widget.members > 0) '${widget.members} private group ${widget.members == 1 ? 'member' : 'members'}',
    ].join(' and ');
    return PopScope(
      canPop: _progress == null,
      child: WarmDialog(
        title: 'Change card type',
        width: 416,
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (_summary case final summary?) ...[
                WarmDialogText(summary),
                for (final issue in _issues) WarmDialogText(issue),
              ] else if (_progress case final done?) ...[
                WarmDialogText('Changing card type… $done of $total'),
                LinearProgressIndicator(value: done / total),
              ] else ...[
                Text(scope, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                if (widget.hidden > 0) WarmDialogText('Includes ${widget.hidden} hidden by your search, filter or folder.'),
                if (widget.members > 0) const WarmDialogText('Group members change only in their group.'),
                DropdownButtonFormField<CardMode>(
                  decoration: const InputDecoration(
                    labelText: 'New card type',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    border: OutlineInputBorder(),
                  ),
                  hint: const Text('Choose a type'),
                  items: [
                    for (final type in [CardMode.character, CardMode.scenario, CardMode.bot]) DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: (type) => setState(() => _type = type),
                ),
                if (widget.members > 0 && _type == CardMode.scenario)
                  const WarmDialogText('In Player mode, mention or select a Scenario member to have them speak.'),
                const WarmDialogText(
                  'New chats use the new type. Existing chats stay the same. Each card keeps its text and instructions, including in exports.',
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (_summary != null)
            warmDialogConfirm(context, label: 'Done', onPressed: () => Navigator.of(context).pop())
          else if (_progress == null) ...[
            warmDialogCancel(context),
            warmDialogConfirm(context, label: _type == null ? 'Change type' : 'Change to ${_type!.label}', onPressed: _type == null ? null : _apply),
          ],
        ],
      ),
    );
  }
}
