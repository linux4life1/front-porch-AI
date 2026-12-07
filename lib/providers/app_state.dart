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

class AppState extends ChangeNotifier {
  int _selectedIndex = 0;
  int get selectedIndex => _selectedIndex;

  int _homeResetTick = 0;
  int get homeResetTick => _homeResetTick;

  bool _sidebarHidden = false;
  bool get sidebarHidden => _sidebarHidden && _selectedIndex == 0;

  void setSidebarHidden(bool hidden, {bool notify = true}) {
    if (_sidebarHidden == hidden) return;
    _sidebarHidden = hidden;
    if (notify) notifyListeners();
  }

  void setIndex(int index) {
    if (index == 0 && _selectedIndex == 0) _homeResetTick++;
    _selectedIndex = index;
    notifyListeners();
  }
}
