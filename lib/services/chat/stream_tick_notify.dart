// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

abstract final class StreamTickNotify {
  static bool active = false;

  static void run(void Function() notify) {
    active = true;
    try {
      notify();
    } finally {
      active = false;
    }
  }
}
