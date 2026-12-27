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
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'waifu_aero.dart';

class WaifuNewPorchCard extends StatelessWidget {
  const WaifuNewPorchCard({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AeroGlass(
    null,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: const Key('waifu-sit-down'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 196),
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.create_new_folder_outlined, size: 44, color: AppColors.frostAccentOf(context)),
              const SizedBox(height: 10),
              Text('New project', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              const Text('Choose a folder, then a coworker.', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    ),
  );
}
