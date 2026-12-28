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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

Future<void> showChatHistoryDialog({
  required BuildContext context,
  required ChatService chatService,
  Future<List<Map<String, dynamic>>> Function()? loadSessions,
  bool startReplacement = true,
  bool closeOnDeleteCurrent = true,
  String title = 'Manage Chats',
  bool allowNew = true,
  Future<void> Function(String sessionId)? onOpen,
  required Future<void> Function() onNewChat,
  Future<bool> Function()? onImport,
  Future<void> Function()? onExport,
}) async {
  final load = loadSessions ?? chatService.getSessions;
  final sessions = await load();
  if (!context.mounted) return;
  await showWarmDialogOf<void>(
    context,
    barrierDismissible: false,
    builder: (_) => ChatHistoryDialog(
      initialSessions: sessions,
      loadSessions: load,
      currentSessionId: chatService.currentSessionId,
      title: title,
      allowNew: allowNew,
      onOpen: onOpen ?? (id) => chatService.loadSession(id),
      onDelete: (ids) =>
          chatService.deleteSessions(ids, startReplacement: startReplacement),
      onSaveMeta: (id, name, desc) async {
        await chatService.renameSession(id, name);
        await chatService.updateSessionDescription(id, desc);
      },
      closeOnDeleteCurrent: closeOnDeleteCurrent,
      onNewChat: onNewChat,
      onImport: onImport,
      onExport: onExport,
      canImport: () => !chatService.isGenerating && !chatService.isSettlingTurn && !chatService.isImporting,
      canExport: () => chatService.messages.isNotEmpty,
      transferState: chatService,
    ),
  );
}

class ChatHistoryDialog extends StatefulWidget {
  const ChatHistoryDialog({
    super.key,
    required this.initialSessions,
    required this.loadSessions,
    this.currentSessionId,
    this.title = 'Manage Chats',
    this.allowNew = true,
    required this.onOpen,
    required this.onDelete,
    required this.onSaveMeta,
    this.closeOnDeleteCurrent = false,
    required this.onNewChat,
    this.onImport,
    this.onExport,
    this.canImport,
    this.canExport,
    this.transferState,
  });

  final List<Map<String, dynamic>> initialSessions;
  final Future<List<Map<String, dynamic>>> Function() loadSessions;
  final String? currentSessionId;
  final String title;
  final bool allowNew;
  final Future<void> Function(String sessionId) onOpen;
  final Future<void> Function(List<String> sessionIds) onDelete;
  final Future<void> Function(String id, String name, String description)
  onSaveMeta;
  final bool closeOnDeleteCurrent;
  final Future<void> Function() onNewChat;
  final Future<bool> Function()? onImport;
  final Future<void> Function()? onExport;
  final bool Function()? canImport;
  final bool Function()? canExport;
  final Listenable? transferState;

  @override
  State<ChatHistoryDialog> createState() => _ChatHistoryDialogState();
}

class _ChatHistoryDialogState extends State<ChatHistoryDialog> {
  late List<Map<String, dynamic>> _sessions = widget.initialSessions;
  final Set<String> _selected = {};
  bool _busy = false;
  bool _working = false;
  String? _error;

  bool _current(Map<String, dynamic> session) =>
      session['is_current'] as bool? ??
      session['id'] == widget.currentSessionId;

  Future<void> _reload() async {
    final next = await widget.loadSessions();
    if (!mounted) return;
    setState(() {
      _sessions = next;
      _selected.retainAll(next.map((s) => s['id'] as String));
    });
  }

  void _open(Future<void> Function() action) {
    if (_busy) return;
    Navigator.of(context).pop();
    unawaited(
      action().catchError((Object e, StackTrace st) {
        debugPrint('[Manage Chats] Opening chat failed: $e\n$st');
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height - 230)
        .clamp(200.0, 590.0)
        .toDouble();
    final allSelected =
        _sessions.isNotEmpty && _selected.length == _sessions.length;
    return PopScope(
      canPop: !_busy,
      child: WarmDialog(
        title: widget.title,
        icon: Icons.chat_bubble_outline,
        width: 720,
        content: SizedBox(
          height: height,
          child: Column(
            children: [
              if (widget.allowNew)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _open(widget.onNewChat),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Start New Chat'),
                  ),
                ),
              if (widget.onImport != null && widget.onExport != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: widget.transferState == null
                      ? _transferButtons()
                      : ListenableBuilder(
                          listenable: widget.transferState!,
                          builder: (_, _) => _transferButtons(),
                        ),
                ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy || _sessions.isEmpty
                        ? null
                        : () => setState(() {
                            if (allSelected) {
                              _selected.clear();
                            } else {
                              _selected.addAll(
                                _sessions.map((s) => s['id'] as String),
                              );
                            }
                          }),
                    child: Text(allSelected ? 'Clear selection' : 'Select all'),
                  ),
                  Text('${_selected.length} selected'),
                  TextButton.icon(
                    onPressed: _busy || _selected.isEmpty
                        ? null
                        : () => _confirmDelete(
                            _sessions
                                .where((s) => _selected.contains(s['id']))
                                .toList(),
                          ),
                    style: TextButton.styleFrom(
                      foregroundColor: StatusColors.dangerOf(context),
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete selected'),
                  ),
                ],
              ),
              if (_working) const LinearProgressIndicator(),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: StatusColors.dangerOf(context)),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: _sessions.isEmpty
                    ? const Center(child: Text('No previous chats found.'))
                    : ListView.builder(
                        itemCount: _sessions.length,
                        itemBuilder: (context, index) => _row(_sessions[index]),
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> s) {
    final id = s['id'] as String;
    final label = s['session_name'] as String? ?? s['preview'] as String;
    final date = s['date'] as DateTime;
    final dateStr =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    final description = s['session_description'] as String?;
    final model = s['last_model'] as String?;
    final userMessageCount = s['user_message_count'] as int? ?? 0;

    final themedShape = Theme.of(context).cardTheme.shape;
    final shape = themedShape is RoundedRectangleBorder
        ? themedShape
        : RoundedRectangleBorder(borderRadius: AppCorners.of(context).circular(12));
    return Card(
      color: AppColors.cardOf(context),
      shape: _current(s)
          ? shape.copyWith(side: BorderSide(color: AppColors.formAccentOf(context)))
          : null,
      child: ListTile(
        leading: Semantics(
          label: 'Select $label',
          child: Checkbox(
            value: _selected.contains(id),
            onChanged: _busy
                ? null
                : (checked) => setState(() {
                    if (checked == true) {
                      _selected.add(id);
                    } else {
                      _selected.remove(id);
                    }
                  }),
          ),
        ),
        title: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$dateStr · ${s['message_count'] ?? 0} messages'
              '${userMessageCount > 0 ? ' · $userMessageCount user' : ''}',
              style: TextStyle(color: AppColors.textTertiary(context)),
            ),
            if (_current(s))
              Text(
                'Current chat',
                style: TextStyle(color: StatusColors.successOf(context)),
              ),
            if (description != null && description.isNotEmpty)
              Text(description, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (model != null && model.isNotEmpty)
              Text(
                'Last recorded model: $model',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            if (s['parent_session'] != null)
              Text('Branched at message #${(s['fork_index'] ?? 0) + 1}'),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                Icons.edit,
                size: 18,
                color: AppColors.iconSecondary(context),
              ),
              tooltip: 'Edit name & description',
              onPressed: _busy ? null : () => _edit(s),
            ),
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: StatusColors.dangerOf(context),
              ),
              tooltip: 'Delete chat',
              onPressed: _busy ? null : () => _confirmDelete([s]),
            ),
          ],
        ),
        onTap: _busy ? null : () => _open(() => widget.onOpen(id)),
      ),
    );
  }

  Widget _transferButtons() => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          onPressed: _busy || !(widget.canImport?.call() ?? true)
              ? null
              : () => _transfer(widget.onImport!),
          child: const Text('Import Chat'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton(
          onPressed: _busy || !(widget.canExport?.call() ?? true)
              ? null
              : () => _transfer(() async {
                  await widget.onExport!();
                  return false;
                }),
          child: const Text('Export Chat'),
        ),
      ),
    ],
  );

  Future<void> _transfer(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final close = await action();
      if (!mounted) return;
      if (close) {
        setState(() => _busy = false);
        Navigator.of(context).pop();
      } else {
        await _reload();
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not transfer chat: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete(List<Map<String, dynamic>> sessions) async {
    if (_busy || sessions.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final deletingCurrent = sessions.any(_current);
    final ids = sessions.map((s) => s['id'] as String).toList();
    final title = ids.length == 1
        ? 'Delete Chat?'
        : 'Delete ${ids.length} Chats?';
    final message = ids.length == 1
        ? 'This will permanently delete this chat and all its messages.\n\n"${sessions.single['preview']}"'
        : 'This will permanently delete the ${ids.length} selected chats and all their messages.';
    try {
      final confirm = await showWarmDialogOf<bool>(
        context,
        builder: (ctx) => WarmDialog(
          title: title,
          destructive: true,
          content: WarmDialogText(message),
          actions: [
            warmDialogCancel(ctx, value: false),
            warmDialogConfirm(
              ctx,
              label: 'Delete',
              onPressed: () => Navigator.pop(ctx, true),
              destructive: true,
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      setState(() => _working = true);
      await widget.onDelete(ids);
      if (!mounted) return;
      if (deletingCurrent && widget.closeOnDeleteCurrent) {
        setState(() => _busy = false);
        Navigator.of(context).pop();
      } else {
        await _reload();
      }
    } catch (e, st) {
      debugPrint('[Manage Chats] Delete failed: $e\n$st');
      if (mounted) {
        setState(() => _error = e is StateError
            ? e.message
            : 'Could not delete chats: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _working = false;
        });
      }
    }
  }

  Future<void> _edit(Map<String, dynamic> session) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final values =
          await showWarmDialogOf<({String name, String description})>(
            context,
            builder: (_) => _SessionMetadataDialog(session: session),
          );
      if (!mounted || values == null) return;
      setState(() => _working = true);
      await widget.onSaveMeta(
        session['id'] as String,
        values.name,
        values.description,
      );
      await _reload();
    } catch (e, st) {
      debugPrint('[Manage Chats] Edit failed: $e\n$st');
      if (mounted) setState(() => _error = 'Could not save chat details: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _working = false;
        });
      }
    }
  }
}

class _SessionMetadataDialog extends StatefulWidget {
  const _SessionMetadataDialog({required this.session});
  final Map<String, dynamic> session;

  @override
  State<_SessionMetadataDialog> createState() => _SessionMetadataDialogState();
}

class _SessionMetadataDialogState extends State<_SessionMetadataDialog> {
  late final _name = TextEditingController(
    text: widget.session['session_name'] ?? '',
  );
  late final _description = TextEditingController(
    text: widget.session['session_description'] ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WarmDialog(
    title: 'Edit Chat Session',
    width: 420,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Session Name'),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _description,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
      ],
    ),
    actions: [
      warmDialogCancel(context),
      warmDialogConfirm(
        context,
        label: 'Save',
        onPressed: () => Navigator.pop(context, (
          name: _name.text.trim(),
          description: _description.text.trim(),
        )),
      ),
    ],
  );
}
