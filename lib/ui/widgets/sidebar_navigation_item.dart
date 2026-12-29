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

class SidebarNavigationItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const SidebarNavigationItem({super.key, required this.icon, required this.label, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final oxygen = ThemeChrome.isOxygen(context);
    final oxygenSelected = isSelected && oxygen;
    final p = AppPalette.of(context);
    final mode = Theme.of(context).brightness;
    final aquaSelected = isSelected && ThemeChrome.isAqua(context);
    final ink = aquaSelected ? AquaChrome.jewelInk(AppPalette.of(context)) : isSelected ? AppColors.textPrimary(context) : AppColors.textSecondary(context);
    final radius = aquaSelected ? AppCorners.of(context).circular(22) : oxygen ? AppCorners.of(context).circular(7) : BorderRadius.circular(8);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          decoration: BoxDecoration(
            color: aquaSelected || oxygenSelected ? null : isSelected ? AppColors.navigationSelectionOf(context) : Theme.of(context).colorScheme.surface.withValues(alpha: 0),
            gradient: aquaSelected ? AquaChrome.actionGradient(p, mode) : oxygenSelected ? OxygenChrome.selectionGradient(p, mode) : null,
            border: oxygenSelected ? Border.all(color: p.amber.withValues(alpha: .75)) : null,
            borderRadius: radius,
          ),
          padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 12.0),
          child: Row(
            children: [
              oxygen ? DecoratedBox(decoration: BoxDecoration(color: OxygenChrome.plate(p), borderRadius: BorderRadius.circular(5), border: Border.all(color: OxygenChrome.edge(p, mode))), child: Icon(icon, color: p.amber, size: 22)) : Icon(icon, color: ink, size: 22),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: ink,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
