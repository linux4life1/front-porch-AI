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

import 'package:front_porch_ai/database/database.dart' show Objective;
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class EditableTaskRow extends StatefulWidget {
  final String description;
  final bool completed;
  final bool stale;
  final bool isCurrent;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final ValueChanged<String> onEdit;

  const EditableTaskRow({
    super.key,
    required this.description,
    required this.completed,
    this.stale = false,
    required this.isCurrent,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  State<EditableTaskRow> createState() => EditableTaskRowState();
}

class EditableTaskRowState extends State<EditableTaskRow> {
  bool _editing = false;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.description);
  }

  @override
  void didUpdateWidget(EditableTaskRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.description != widget.description) {
      _controller.text = widget.description;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_controller.text.trim().isNotEmpty) {
      widget.onEdit(_controller.text.trim());
    }
    setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: widget.stale ? null : widget.onToggle,
            child: Icon(
              widget.stale
                  ? Icons.remove_circle_outline
                  : widget.completed
                  ? Icons.check_box
                  : Icons.check_box_outline_blank,
              size: 16,
              color: widget.stale
                  ? AppColors.textTertiary(context)
                  : widget.completed
                  ? AppColors.bondHighOf(context)
                  : widget.isCurrent
                  ? AppColors.taskAccentOf(context)
                  : AppColors.iconSecondary(context),
            ),
          ),
          const SizedBox(width: 6),

          Expanded(
            child: _editing
                ? TextField(
                    controller: _controller,
                    autofocus: true,
                    style: TextStyle(color: AppColors.textPrimary(context), fontSize: 11),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      filled: true,
                      fillColor: AppColors.surfaceContainerOf(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: BorderSide(color: AppColors.taskAccentOf(context)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: BorderSide(color: AppColors.taskAccentOf(context)),
                      ),
                    ),
                    onSubmitted: (_) => _save(),
                  )
                : GestureDetector(
                    onTap: widget.stale ? null : widget.onToggle,
                    child: Text(
                      widget.stale ? '${widget.description}  · stale-skipped' : widget.description,
                      style: TextStyle(
                        fontSize: 11,
                        fontStyle: widget.stale ? FontStyle.italic : FontStyle.normal,
                        color: widget.stale || widget.completed
                            ? AppColors.textTertiary(context)
                            : widget.isCurrent
                            ? AppColors.textPrimary(context)
                            : AppColors.textSecondary(context),
                        decoration: widget.completed && !widget.stale ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
          ),

          if (widget.isCurrent && !_editing)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text('◂', style: TextStyle(fontSize: 10, color: AppColors.taskAccentOf(context))),
            ),

          const SizedBox(width: 4),

          if (_editing)
            GestureDetector(
              onTap: _save,
              child: Icon(Icons.check, size: 14, color: AppColors.bondHighOf(context)),
            )
          else
            GestureDetector(
              onTap: () => setState(() => _editing = true),
              child: Icon(Icons.edit, size: 12, color: AppColors.iconSecondary(context)),
            ),

          const SizedBox(width: 4),

          GestureDetector(
            onTap: widget.onDelete,
            child: Icon(Icons.close, size: 12, color: AppColors.iconSecondary(context)),
          ),
        ],
      ),
    );
  }
}

class AmbitionServedChip extends StatelessWidget {
  final String? servedAmbition;

  const AmbitionServedChip({super.key, required this.servedAmbition});

  @override
  Widget build(BuildContext context) {
    final text = servedAmbition?.trim() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    final amber = AppColors.porchAmberOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Tooltip(
        message: 'A step toward: $text',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🧭', style: TextStyle(fontSize: 9)),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: amber),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ObjectiveSetAsideTag extends StatelessWidget {
  final bool dormant;

  const ObjectiveSetAsideTag({super.key, required this.dormant});

  @override
  Widget build(BuildContext context) {
    if (!dormant) return const SizedBox.shrink();
    final color = AppColors.textTertiary(context);
    return Semantics(
      label: 'Set aside for now',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Tooltip(
          message:
              'Set aside for now: the story cannot act on it yet. It '
              'comes back when it can.',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bedtime_outlined, size: 11, color: color),
              const SizedBox(width: 4),
              Text(
                'set aside',
                style: TextStyle(fontSize: 9.5, fontStyle: FontStyle.italic, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SecondaryObjectiveRow extends StatefulWidget {
  final ChatService chatService;
  final Objective objective;

  const SecondaryObjectiveRow({super.key, required this.chatService, required this.objective});

  @override
  State<SecondaryObjectiveRow> createState() => _SecondaryObjectiveRowState();
}

class _SecondaryObjectiveRowState extends State<SecondaryObjectiveRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final obj = widget.objective;
    final tasks = widget.chatService.tasksForObjective(obj);
    final completedCount = completedQuestTaskCount(tasks);
    final countable = countableQuestTaskCount(tasks);
    final dormant = objectiveIsDormant(obj);

    final row = Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: AppColors.surfaceContainerOf(context), borderRadius: BorderRadius.circular(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: tasks.isEmpty ? null : () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                Icon(
                  tasks.isEmpty
                      ? Icons.circle_outlined
                      : _expanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_right,
                  size: tasks.isEmpty ? 10 : 14,
                  color: AppColors.iconSecondary(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(obj.objective, style: TextStyle(fontSize: 11, color: AppColors.textPrimary(context))),
                ),
                if (tasks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      '$completedCount/$countable',
                      style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context)),
                    ),
                  ),
                InkWell(
                  onTap: () => widget.chatService.promoteObjective(obj),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.keyboard_double_arrow_up, size: 14, color: AppColors.taskAccentOf(context)),
                  ),
                ),
                InkWell(
                  onTap: () => widget.chatService.clearObjective(obj),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.close, size: 14, color: AppColors.negativeAccentOf(context)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: AmbitionServedChip(servedAmbition: obj.servedAmbition),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: ObjectiveSetAsideTag(dormant: dormant),
          ),
          if (_expanded && tasks.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...tasks.asMap().entries.map((entry) {
              final i = entry.key;
              final task = entry.value;
              final completed = objectiveTaskIsCompleted(task);
              final stale = objectiveTaskIsStale(task);
              final isCurrent = objectiveTaskIsOpen(task) && tasks.take(i).every((t) => !objectiveTaskIsOpen(t));
              return EditableTaskRow(
                key: ValueKey('side_task_${obj.id}_$i'),
                description: task['description'] as String,
                completed: completed,
                stale: stale,
                isCurrent: isCurrent,
                onToggle: () => widget.chatService.toggleTask(obj, i),
                onDelete: () => widget.chatService.removeTask(obj, i),
                onEdit: (newText) => widget.chatService.updateTask(obj, i, newText),
              );
            }),
          ],
        ],
      ),
    );
    return dormant ? Opacity(opacity: 0.6, child: row) : row;
  }
}
