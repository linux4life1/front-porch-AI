import 'dart:io';
import 'package:path/path.dart' as path_lib;
import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

String? modelListStart(List<FileSystemEntity> models, String? lastUsed) {
  if (lastUsed == null) return null;
  for (final m in models) {
    if (path_lib.equals(m.path, lastUsed)) return m.path;
  }
  return null;
}

class ModelSelector extends StatelessWidget {
  const ModelSelector({
    super.key,
    required this.models,
    required this.selectedModelPath,
    required this.onChanged,
    this.showManagedByKcpps = false,
    this.emptyMessage = 'No models found.',
  });

  static const _managedSentinel = '';

  final List<FileSystemEntity> models;

  final String? selectedModelPath;

  final ValueChanged<String?> onChanged;

  final bool showManagedByKcpps;

  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.surfaceContainerOf(context);
    final textTheme = Theme.of(context).textTheme;

    if (!showManagedByKcpps && models.isEmpty) {
      return Text(emptyMessage, style: TextStyle(color: StatusColors.cautionOf(context)));
    }

    final rawPaths = models.map((f) => path_lib.normalize(f.path)).toSet().toList();
    if (selectedModelPath != null) {
      final n = path_lib.normalize(selectedModelPath!);
      if (!rawPaths.contains(n)) rawPaths.insert(0, n);
    }

    final items = <DropdownMenuItem<String>>[];
    if (showManagedByKcpps) {
      items.add(DropdownMenuItem<String>(value: _managedSentinel, child: const Text('None (Managed by kcpps)')));
    }
    for (final p in rawPaths) {
      items.add(DropdownMenuItem<String>(value: p, child: Text(p.split(Platform.pathSeparator).last)));
    }

    final String? currentValue = selectedModelPath != null
        ? path_lib.normalize(selectedModelPath!)
        : showManagedByKcpps
        ? _managedSentinel
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: colors, borderRadius: BorderRadius.circular(8)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: currentValue,
          hint: Text('Choose a model', style: TextStyle(color: AppColors.textSecondary(context))),
          isExpanded: true,
          dropdownColor: colors,
          style:
              textTheme.bodyMedium?.apply(color: AppColors.textPrimary(context)) ??
              TextStyle(color: AppColors.textPrimary(context)),
          icon: Icon(Icons.arrow_drop_down, color: AppColors.textSecondary(context)),
          items: items,
          onChanged: (val) {
            if (val == _managedSentinel) {
              onChanged(null);
            } else {
              onChanged(val);
            }
          },
        ),
      ),
    );
  }
}
