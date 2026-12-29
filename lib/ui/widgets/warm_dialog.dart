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

import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/theme/creator_palette.dart';

Future<T?> showWarmDialog<T>(
  BuildContext context, {
  required String title,
  required Widget content,
  List<Widget>? actions,
  IconData? icon,
  Color? accent,
  bool destructive = false,
  double width = 320,
  bool barrierDismissible = true,
}) {
  return showWarmDialogOf<T>(
    context,
    barrierDismissible: barrierDismissible,
    builder: (_) => WarmDialog(title: title, content: content, actions: actions, icon: icon, accent: accent, destructive: destructive, width: width),
  );
}

Future<T?> showWarmDialogOf<T>(BuildContext context, {required WidgetBuilder builder, bool barrierDismissible = true}) {
  return showDialog<T>(context: context, barrierDismissible: barrierDismissible, builder: builder);
}

class WarmDialog extends StatelessWidget {
  const WarmDialog({super.key, required this.title, required this.content, this.actions, this.icon, this.accent, this.destructive = false, this.width = 320});
  final String title;
  final Widget content;
  final List<Widget>? actions;
  final IconData? icon;
  final Color? accent;
  final bool destructive;
  final double width;

  static const _creatorBodyWidth = 472.0;

  @override
  Widget build(BuildContext ctx) {
    final studio = ctx.creatorPalette;
    if (studio != null) return _creator(ctx, studio);
    final tint = destructive ? AppColors.negativeAccentOf(ctx) : accent;
    return AlertDialog(
      backgroundColor: ThemeChrome.isAero(ctx) ? AppColors.surfaceOf(ctx).withValues(alpha: .80) : AppColors.surfaceOf(ctx),
      surfaceTintColor: ThemeChrome.enabled(ctx) ? Colors.transparent : null,
      shape: RoundedRectangleBorder(
        borderRadius: AppCorners.of(ctx).circular(12),
        side: BorderSide(color: tint?.withValues(alpha: 0.5) ?? (ThemeChrome.enabled(ctx) ? ThemeChrome.edge(ctx) : AppColors.borderOf(ctx).withValues(alpha: 0.6))),
      ),
      title: Row(
        children: [
          if (icon != null) ...[Icon(icon, color: tint ?? AppColors.iconSecondary(ctx), size: 22), const SizedBox(width: 10)],
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: destructive ? AppColors.negativeAccentOf(ctx) : AppColors.textPrimary(ctx)),
            ),
          ),
        ],
      ),
      content: SizedBox(width: width, child: content),
      actions: actions,
    );
  }

  Widget _creator(BuildContext ctx, CreatorPalette studio) {
    final tint = destructive ? studio.bad : (accent ?? studio.amber);
    return AlertDialog(
      backgroundColor: studio.card,
      surfaceTintColor: studio.card,
      shape: RoundedRectangleBorder(
        borderRadius: AppCorners.of(ctx).circular(20),
        side: BorderSide(color: studio.line),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      buttonPadding: const EdgeInsets.symmetric(horizontal: 10),
      title: Row(
        spacing: 10,
        children: [
          if (icon != null) Icon(icon, color: tint, size: 22),
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 0, height: 1.2, color: destructive ? studio.bad : studio.ink),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: _creatorBodyWidth,
        child: DefaultTextStyle.merge(style: const TextStyle(letterSpacing: 0), child: content),
      ),
      actions: actions,
    );
  }
}

class WarmDialogText extends StatelessWidget {
  const WarmDialogText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final studio = context.creatorPalette;
    return Text(
      text,
      style: studio == null
          ? TextStyle(color: AppColors.textSecondary(context), height: 1.5)
          : TextStyle(color: studio.prose, fontSize: 14, height: 1.5, letterSpacing: 0),
    );
  }
}

Widget warmDialogCancel(BuildContext context, {String label = 'Cancel', Object? value}) {
  final studio = context.creatorPalette;
  if (studio != null) {
    return SizedBox(
      height: 44,
      child: TextButton(
        onPressed: () => Navigator.of(context).pop(value),
        style: TextButton.styleFrom(
          foregroundColor: studio.prose,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: AppCorners.of(context).circular(12)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0)),
      ),
    );
  }
  return TextButton(
    onPressed: () => Navigator.of(context).pop(value),
    style: ThemeChrome.neutralButtonStyle(context),
    child: Text(label, style: TextStyle(color: AppColors.textSecondary(context))),
  );
}

Widget warmDialogConfirm(BuildContext context, {required String label, required VoidCallback? onPressed, bool destructive = false, Color? accent, Key? key}) {
  final studio = context.creatorPalette;
  if (studio != null) {
    final fill = destructive ? studio.bad : (accent ?? studio.amber);
    return SizedBox(
      height: 44,
      child: ElevatedButton(
        key: key,
        style: ElevatedButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: studio.amberInk,
          disabledBackgroundColor: fill.withValues(alpha: 0.4),
          disabledForegroundColor: studio.amberInk.withValues(alpha: 0.7),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: AppCorners.of(context).circular(12)),
        ),
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0)),
      ),
    );
  }
  final bg = destructive ? AppColors.negativeAccentOf(context) : (accent ?? AppColors.porchAmberOf(context));
  final onBright = ThemeData.estimateBrightnessForColor(bg) == Brightness.light;
  final aquaJewel = !destructive && ThemeChrome.isAqua(context) && (bg == AppColors.porchAmberOf(context) || bg == AppColors.formAccentOf(context));
  return ElevatedButton(
    key: key,
    style: ElevatedButton.styleFrom(
      backgroundColor: aquaJewel ? AquaChrome.jewelFill(AppPalette.of(context)) : bg,
      foregroundColor: aquaJewel ? AquaChrome.jewelInk(AppPalette.of(context)) : bg == AppColors.porchAmberOf(context) || bg == AppColors.formAccentOf(context)
          ? AppColors.onAccentOf(context)
          : !onBright
          ? StatusColors.onFill
          // theme-keep: a danger or caller fill keeps Porch's dark ink.
          : AppColors.onChaosAccent,
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}
