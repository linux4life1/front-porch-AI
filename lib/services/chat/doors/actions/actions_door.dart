// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class ActionsDoor extends ChangeNotifier {
  ActionsDoor({required ChatSessionState session, required UserPersonaService personas, required LlmLanes lanes})
    : _session = session,
      _personas = personas,
      _lanes = lanes;

  final ChatSessionState _session;
  final UserPersonaService _personas;

  final LlmLanes _lanes;

  List<String> _suggestedActions = [];
  bool _isGeneratingActions = false;
  ChatMessage? _suggestedActionsAnchor;

  bool _suggestionsStillFor(ChatMessage? anchor) => anchor != null && _session.messages.isNotEmpty && identical(_session.messages.last, anchor);

  List<String> get suggestedActions => _suggestionsStillFor(_suggestedActionsAnchor) ? _suggestedActions : const [];

  bool get isGeneratingActions => _isGeneratingActions && _suggestionsStillFor(_suggestedActionsAnchor);

  void clearSuggestions() {
    if (_suggestedActions.isNotEmpty || _isGeneratingActions || _suggestedActionsAnchor != null) {
      _suggestedActions = [];
      _isGeneratingActions = false;
      _suggestedActionsAnchor = null;
      notifyListeners();
    }
  }

  Future<void> generateActions() async {
    if (_session.messages.isEmpty) return;
    final anchor = _session.messages.last;
    if (_isGeneratingActions && identical(_suggestedActionsAnchor, anchor)) {
      return;
    }

    _isGeneratingActions = true;
    _suggestedActions = [];
    _suggestedActionsAnchor = anchor;
    notifyListeners();

    try {
      if (!_lanes.mouth.isReady) {
        debugPrint('[Actions] ✗ LLM not ready');
        return;
      }

      final recentMessages = _session.messages.length > 6 ? _session.messages.sublist(_session.messages.length - 6) : _session.messages;

      final contextText = recentMessages
          .where((m) => !m.isPrivateCutaway)
          .map((m) {
            return '${m.sender}: ${m.text}';
          })
          .join('\n');

      final userName = _personas.persona.name;

      final prompt =
          'Suggest 4 short actions $userName could do next. '
          'Each action must be a BRIEF LABEL (5-10 words max) describing what to do, NOT a full response. '
          'Think of these as button labels or menu items.\n\n'
          'Examples of GOOD actions:\n'
          '1. Kiss them and pull them closer\n'
          '2. Ask about their day at work\n'
          '3. Tease them by pulling away\n'
          '4. Suggest moving somewhere private\n\n'
          'Examples of BAD actions (too long, too detailed):\n'
          '1. *I lean in and press my lips against theirs, tasting...*\n\n'
          'Recent conversation:\n$contextText\n\n'
          'Write 4 short action labels for $userName (numbered 1-4, one per line):';

      final params = GenerationParams(
        prompt: prompt,
        maxLength: 300,
        temperature: 0.8,
        reasoningEnabled: false,
        reasoningMaxTokens: 0,
        mandatoryReasoningHeadroom: true,
        stopSequences: ['\n\n\n'],
      );

      String responseText = '';
      await for (final chunk in _lanes.mouthGenerateStream(params)) {
        responseText += chunk;
      }
      responseText = responseText.trim();

      debugPrint('[Actions] Raw response:\n$responseText');

      final lines = responseText.split('\n');
      var actions = <String>[];

      for (final line in lines) {
        var cleanLine = line.trim().replaceAll(RegExp(r'^\*+|\*+$|^_+|_+$'), '').trim();
        final match = RegExp(r'^\s*(?:\d+[\.\)]|[-*•]|)\s*(.+)$').firstMatch(cleanLine);
        if (match != null) {
          final action = match.group(1)!.trim().replaceAll(RegExp(r'\*$'), '');
          if (action.isNotEmpty && !action.toLowerCase().contains('here are') && !action.endsWith(':')) {
            actions.add(action);
          }
        }
      }

      if (actions.isEmpty) {
        for (final line in lines) {
          final cleanLine = line.trim();
          if (cleanLine.isNotEmpty && !cleanLine.endsWith(':') && !cleanLine.toLowerCase().contains('here are')) {
            actions.add(cleanLine);
          }
        }
      }

      if (!identical(_suggestedActionsAnchor, anchor) || !_suggestionsStillFor(anchor)) {
        debugPrint('[Actions] ✗ Chat moved on before suggestions landed');
        return;
      }
      if (actions.isNotEmpty) {
        _suggestedActions = actions.take(6).toList(); // cap at 6
        debugPrint('[Actions] ✅ Generated ${_suggestedActions.length} suggestions');
      } else {
        debugPrint('[Actions] ✗ Could not parse any actions from response');
      }
    } catch (e) {
      debugPrint('[Actions] ✗ Generation failed: $e');
    } finally {
      if (identical(_suggestedActionsAnchor, anchor)) {
        _isGeneratingActions = false;
        if (_suggestionsStillFor(anchor)) {
          notifyListeners();
        } else {
          _suggestedActions = [];
          _suggestedActionsAnchor = null;
        }
      }
    }
  }
}
