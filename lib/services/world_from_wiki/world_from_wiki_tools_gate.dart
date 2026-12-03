// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/chat.dart';

enum WorldToolsGate { ready, checking, notRunning, notChecked, failed }

WorldToolsGate worldFromWikiToolsGate(StudioToolCheck check) {
  if (check.testing) return WorldToolsGate.checking;
  if (check.support == ToolCallSupport.unsupported) {
    return WorldToolsGate.failed;
  }
  if (!check.backendReady) return WorldToolsGate.notRunning;
  if (check.support == ToolCallSupport.supported) return WorldToolsGate.ready;
  return WorldToolsGate.notChecked;
}

String? worldFromWikiToolsCopy(WorldToolsGate gate, {bool onPhone = false}) {
  switch (gate) {
    case WorldToolsGate.ready:
      return null;
    case WorldToolsGate.checking:
      return 'Checking whether this model can use tools…';
    case WorldToolsGate.notRunning:
      return 'This wizard needs a model that can use tools, and the app '
          'checks that by asking the model itself, so it has to be running '
          'first. ${onPhone ? 'Start it on the Models page' : 'Press Start Backend above'} '
          '(or connect your online provider), and the check runs by itself.';
    case WorldToolsGate.notChecked:
      return "This model hasn't been checked for tools yet. Next checks it "
          'first (on a local server that loads the model), or press Check '
          'now.';
    case WorldToolsGate.failed:
      return 'This model was tested and didn\'t answer the tool-calling check '
          'correctly, so it can\'t be used for World from Wiki. Next (or '
          'Check now) asks it again; if it still answers in words, pick a '
          'different model (for example Qwen 3 or Gemma 4).';
  }
}

bool worldFromWikiToolsCanRetest(WorldToolsGate gate) =>
    gate == WorldToolsGate.notChecked || gate == WorldToolsGate.failed;
