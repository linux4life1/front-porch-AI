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

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

const kWaifuWorkStripMaxHeight = 180.0;
const kWaifuWorkStripMaxLines = 8;
const kWaifuWorkStripMaxChars = 400;

String waifuClipWorkPreview(String raw) {
  if (raw.isEmpty) return raw;
  var t = raw;
  final lines = t.split('\n');
  if (lines.length > kWaifuWorkStripMaxLines) {
    t = '${lines.take(kWaifuWorkStripMaxLines).join('\n')}\n…';
  }
  if (t.length > kWaifuWorkStripMaxChars) {
    t = '${t.substring(0, kWaifuWorkStripMaxChars).trimRight()}…';
  }
  return t;
}

class WaifuWorkStrip extends StatelessWidget {
  const WaifuWorkStrip({
    super.key,
    required this.record,
    required this.name,
    this.writes = const [],
    this.verifiedPaths = const [],
    this.onClose,
    this.onFullDiff,
    this.inSidebar = false,
  });

  final bool inSidebar;
  final WaifuWriteRecord record;

  final String name;
  final List<WaifuWriteRecord> writes;
  final List<String> verifiedPaths;
  final VoidCallback? onClose;
  final VoidCallback? onFullDiff;

  @override
  Widget build(BuildContext context) {
    final amber = inSidebar ? AppColors.frostAccentOf(context) : AppColors.porchAmberOf(context);
    final before = record.before.isEmpty ? '(no previous text supplied)' : waifuClipWorkPreview(record.before);
    final after = record.after.isEmpty ? '(no replacement text supplied)' : waifuClipWorkPreview(record.after);
    final files = writes.isEmpty ? [record] : writes;
    final headline = waifuTurnReceiptHeadline(files, name: name);
    final paths = waifuTurnTouchedPaths(files);
    final verify = waifuTurnVerifyLine(verifiedPaths);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: kWaifuWorkStripMaxHeight),
      child: Container(
        key: const Key('waifu-work-strip'),
        width: double.infinity,
        margin: inSidebar ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context).withValues(alpha: .72),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.frostAccentOf(context).withValues(alpha: 0.45)),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      headline.isEmpty ? '$name changed ${record.relativePath}' : headline,
                      key: const Key('waifu-work-strip-headline'),
                      style: TextStyle(color: amber, fontWeight: FontWeight.w600, fontSize: 13),
                      maxLines: inSidebar ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      key: const Key('waifu-work-strip-close'),
                      tooltip: 'Dismiss',
                      visualDensity: VisualDensity.compact,
                      onPressed: onClose,
                      icon: Icon(Icons.close, size: 18, color: AppColors.iconSecondary(context)),
                    ),
                ],
              ),
              if (onFullDiff != null)
                TextButton.icon(onPressed: onFullDiff, icon: const Icon(Icons.difference_outlined, size: 16), label: const Text('Full diff')),
              if (paths.length > 1) ...[
                const SizedBox(height: 6),
                Wrap(
                  key: const Key('waifu-work-strip-files'),
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final path in paths)
                      Text(
                        path,
                        style: TextStyle(color: AppColors.textSecondary(context), fontFamily: 'monospace', fontSize: 12),
                      ),
                  ],
                ),
              ],
              if (verify.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  verify,
                  key: const Key('waifu-work-strip-verify'),
                  style: TextStyle(color: AppColors.textSecondary(context), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 8),
              Text(record.relativePath, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              const SizedBox(height: 6),
              for (final (prefix, value, ink) in [('−', before, AppColors.negativeAccentOf(context)), ('+', after, AppColors.verifiedAccentOf(context))])
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  color: ink.withValues(alpha: .18),
                  child: SelectableText(
                    value.split('\n').map((line) => '$prefix  $line').join('\n'),
                    style: TextStyle(color: AppColors.textPrimary(context), fontFamily: 'monospace', fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
