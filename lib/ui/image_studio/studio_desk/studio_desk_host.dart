// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';

abstract interface class StudioDeskHost {
  BuildContext get context;
  bool get mounted;
  bool get editing;
  bool get configurationLocked;
  void rebuildState(VoidCallback fn);
}
