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

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'package:front_porch_ai/utils/utils.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/turn/pov_controls.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'package:front_porch_ai/ui/dialogs/journal/journal.dart';

import 'journal_card_editor.dart';
import 'journal_promises_tab.dart';
import 'journal_timeline_tab.dart';

class JournalDialog extends StatefulWidget {
  final ChatService chatService;
  final String ownerId;
  final String ownerName;

  final ValueChanged<int>? onJumpToMessage;

  const JournalDialog({super.key, required this.chatService, required this.ownerId, required this.ownerName, this.onJumpToMessage});

  static Future<void> show(
    BuildContext context, {
    required ChatService chatService,
    required String ownerId,
    required String ownerName,
    ValueChanged<int>? onJumpToMessage,
  }) => showDialog(
    context: context,
    builder: (_) => JournalDialog(chatService: chatService, ownerId: ownerId, ownerName: ownerName, onJumpToMessage: onJumpToMessage),
  );

  @override
  State<JournalDialog> createState() => _JournalDialogState();
}

class _JournalDialogState extends State<JournalDialog> {
  late String _ownerId = widget.ownerId;
  late String _ownerName = widget.ownerName;
  List<JournalMemoryData> _cards = const [];
  bool _loading = true;
  String? _restoreSession;

  ChatService get _chat => widget.chatService;

  List<int> _decodeReceipts(String? raw) => decodeReceiptIds(raw);

  int get _belongingsCount => _cards.where((c) => c.category == 'item').length;

  List<JournalMemoryData> get _diaryCards => _cards.where((c) => c.category != 'item').toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessionId = _chat.currentSessionId;
    final owner = _ownerId;
    final cards = sessionId == null ? const <JournalMemoryData>[] : await _chat.journalStore.cardsFor(sessionId, owner);
    if (!mounted || owner != _ownerId || sessionId != _chat.currentSessionId) return;
    setState(() {
      _cards = JournalReadingOrder.cards(cards);
      _restoreSession = _chat.orphanedSources(owner, cards).isEmpty ? null : sessionId;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.journalAccentOf(context);
    final userName = Provider.of<UserPersonaService>(context, listen: false).persona.name;
    final owners = _chat.cast.where((p) => !p.isLite).toList();
    final pinnedCount = _cards.where((c) => c.pinned).length;

    return Dialog(
      backgroundColor: AppColors.cardOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 560,
        height: 620,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('📖', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Expanded(
                  child: owners.length > 1
                      ? JournalOwnerDropdown(
                          owners: owners,
                          ownerId: _ownerId,
                          onChanged: (id) {
                            setState(() {
                              _ownerId = id;
                              _ownerName = owners.firstWhere((p) => p.id == id).name;
                              _loading = true;
                            });
                            _load();
                          },
                        )
                      : Text(
                          "$_ownerName's Journal",
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                TextButton.icon(
                  onPressed: () => _plantMemory(userName),
                  icon: Icon(Icons.spa, size: 15, color: accent),
                  label: Text('Plant a memory', style: TextStyle(fontSize: 12, color: accent)),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: AppColors.iconSecondary(context)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: Text(
                '${_cards.length} '
                'memor${_cards.length == 1 ? 'y' : 'ies'} from this chat'
                '${pinnedCount > 0 ? ' · $pinnedCount pinned' : ''}'
                ' · memories stay inside this chat',
                style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
              ),
            ),
            if (_restoreSession case final String session when !_loading)
              TextButton(
                onPressed: () async {
                  final changed = await _chat.restoreOrphanedSources(session, _ownerId);
                  if (!mounted) return;
                  if (!changed) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Could not update these sources. Wait for the turn to finish and try again.'),
                    ));
                  }
                  await _load();
                },
                child: Text('Restore sources from removed memories for $_ownerName'),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: DefaultTabController(
                length: 4,
                child: Column(
                  children: [
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: accent,
                      unselectedLabelColor: AppColors.textTertiary(context),
                      indicatorColor: accent,
                      labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      tabs: [
                        const Tab(height: 34, text: 'Diary'),
                        const Tab(height: 34, text: 'Promises'),
                        Tab(height: 34, text: _belongingsCount == 0 ? 'Belongings' : 'Belongings ($_belongingsCount)'),
                        const Tab(height: 34, text: 'Our Story'),
                      ],
                    ),
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: TabBarView(
                          children: [
                            _loading
                                ? Center(child: CircularProgressIndicator(color: accent))
                                : _diaryCards.isEmpty
                                ? JournalEmptyNote(
                                    message:
                                        'No memories yet.\n\n$_ownerName '
                                        'writes journal entries as you '
                                        'chat — moments that mattered, things '
                                        'learned about you, and promises '
                                        'made, each stamped with how it felt. '
                                        'You can also plant one yourself.',
                                  )
                                : _cardList(userName, categories: kJournalDisplayCategories.where((c) => c != 'item').toList()),
                            JournalPromisesTab(chat: _chat, ownerId: _ownerId, ownerName: widget.ownerName),
                            _loading
                                ? Center(child: CircularProgressIndicator(color: accent))
                                : _belongingsCount == 0
                                ? JournalEmptyNote(
                                    message:
                                        'No belongings notes yet.\n\nWhen '
                                        '$_ownerName sets something down, '
                                        'hands it over, or changes outfits, a '
                                        'short placement memory lands here — '
                                        'so "where are my keys?" has an '
                                        'answer without scrolling the whole '
                                        'diary.',
                                  )
                                : _cardList(userName, categories: const ['item']),
                            JournalTimelineTab(chat: _chat, ownerId: _ownerId, onJumpToMessage: widget.onJumpToMessage),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardList(String userName, {required List<String> categories}) {
    return JournalCardList(
      cards: _cards,
      categories: categories,
      userName: userName,
      storyStartDate: _chat.timeService.startDate,
      onPinToggle: (card) async {
        await _chat.journalStore.setPinned(card.id, !card.pinned);
        await _load();
      },
      onEdit: (card) => _editCard(card, userName),
      sourceAction: (card) {
        if (_chat.activeGroup == null || _decodeReceipts(card.sourceMessageIds).isEmpty ||
            (!_chat.realism.deps.services.storage.memorySettings.groupPresenceContextEnabled && !_chat.povHidden(card))) {
          return null;
        }
        final hidden = _chat.povHidden(card);
        return TextButton(
          onPressed: () async {
            final changed = await _chat.setPovHidden(card, !hidden);
            if (!mounted) return;
            if (!changed) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Could not update these sources. Wait for the turn to finish and try again.'),
              ));
            }
            await _load();
          },
          child: Text(hidden ? 'Restore source messages for $_ownerName'
              : 'Hide source messages from $_ownerName'),
        );
      },
      onDelete: _deleteCard,
      onShowReceipts: _showReceipts,
    );
  }

  Future<void> _plantMemory(String userName) async {
    final sessionId = _chat.currentSessionId;
    final owner = _ownerId;
    if (sessionId == null) return;
    final draft = await JournalCardEditorDialog.show(context, title: 'Plant a memory in $_ownerName\'s journal', userName: userName);
    if (draft == null || !mounted || sessionId != _chat.currentSessionId) return;
    final storage = Provider.of<StorageService>(context, listen: false);
    await _chat.journalStore.addCard(
      sessionId: sessionId,
      characterId: owner,
      content: draft.content,
      category: draft.category,
      emotionLabel: draft.feeling,
      storyDay: _chat.timeService.dayCount,
      storyClock: _chat.timeService.storyClockIso,
      maxCards: storage.memorySettings.journalMaxCards,
    );
    await _chat.invalidatePovRecap(sessionId, owner);
    await _load();
  }

  Future<void> _editCard(JournalMemoryData card, String userName) async {
    final draft = await JournalCardEditorDialog.show(
      context,
      title: 'Edit memory',
      userName: userName,
      showCategory: false,
      initialContent: card.content,
      initialFeeling: card.emotionLabel,
    );
    if (draft == null || !mounted || _chat.currentSessionId != card.sessionId) return;
    await _chat.journalStore.reviseCard(card, content: draft.content, feeling: draft.feeling);
    await _chat.invalidatePovRecap(card.sessionId, card.characterId);
    await _load();
  }

  Future<void> _deleteCard(JournalMemoryData card) async {
    if (_chat.povHidden(card)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Restore hidden source messages before retiring this memory.'),
      ));
      return;
    }
    final confirmed = await showRetireMemoryDialog(context, card.content);
    if (confirmed != true || !mounted || _chat.currentSessionId != card.sessionId || _chat.povHidden(card)) return;
    await _chat.journalStore.retireCard(card.id);
    await _chat.invalidatePovRecap(card.sessionId, card.characterId);
    await _load();
  }

  Future<void> _showReceipts(JournalMemoryData card) async {
    final positions = _decodeReceipts(card.sourceMessageIds);
    final messages = _chat.messages;
    final entries = [
      for (final pos in positions)
        if (pos >= 0 && pos < messages.length)
          (
            pos: pos,
            line:
                '#${pos + 1}  ${messages[pos].sender}: '
                '${messages[pos].displayText}',
          ),
    ];
    final jump = widget.onJumpToMessage;
    final jumpTo = await showJournalReceiptsDialog(context, entries: entries, canJump: jump != null);
    if (jumpTo == null || jump == null || !mounted) return;
    Navigator.of(context).pop();
    jump(jumpTo);
  }
}
