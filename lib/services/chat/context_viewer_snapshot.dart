// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Context Budget snapshot model + in-memory store. Persisted per chat session
// as sessions.context_budget_json (schema v44). Keeps ChatService thin.

import 'dart:convert';

const kLegacyDroppedMessagesKey = 'Dropped Messages';

const kHistoryTruncatedMarker = '[Earlier messages truncated — see the recap below for context]';

enum ContextBudgetSource { none, lastSend, estimate }

class ContextViewerSnapshot {
  final Map<String, int> budget;
  final Map<String, String> sections;
  final ContextBudgetSource source;
  final DateTime? assembledAt;
  final int? contextLimit;

  final int droppedMessages;

  // A receipt for this send, independent of private text and the live mood.
  // Older records do not say whether a cue was included.
  final bool? innerLifeCueSent;
  String get innerLifeNote => switch (innerLifeCueSent) {
    true => 'Inner Life · Cue sent. Private wording hidden.',
    false => 'Inner Life · No cue sent for this reply.',
    null => 'Inner Life · Cue status unavailable for this older reply.',
  };

  const ContextViewerSnapshot({
    required this.budget,
    required this.sections,
    this.source = ContextBudgetSource.lastSend,
    this.assembledAt,
    this.contextLimit,
    this.droppedMessages = 0,
    this.innerLifeCueSent,
  });

  bool get isEmpty => budget.isEmpty;

  Map<String, dynamic> toJson() => {
    'budget': budget,
    'sections': sections,
    'source': source.name,
    if (innerLifeCueSent != null) 'innerLifeCueSent': innerLifeCueSent,
    if (assembledAt != null) 'assembledAt': assembledAt!.toIso8601String(),
    if (contextLimit != null) 'contextLimit': contextLimit,
    if (droppedMessages > 0) 'droppedMessages': droppedMessages,
  };

  String toJsonString() => jsonEncode(toJson());

  static ContextViewerSnapshot? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final budgetRaw = map['budget'];
    final sectionsRaw = map['sections'];
    if (budgetRaw is! Map) return null;

    final budget = <String, int>{};
    budgetRaw.forEach((k, v) {
      final n = v is num ? v.toInt() : int.tryParse('$v');
      if (n != null && n > 0) budget['$k'] = n;
    });
    final legacyDropped = budget.remove(kLegacyDroppedMessagesKey) ?? 0;
    if (budget.isEmpty) return null;
    final droppedRaw = map['droppedMessages'];
    final dropped = droppedRaw is num ? droppedRaw.toInt() : int.tryParse('${droppedRaw ?? ''}') ?? legacyDropped;

    final sections = <String, String>{};
    if (sectionsRaw is Map) {
      sectionsRaw.forEach((k, v) {
        if (v != null) sections['$k'] = '$v';
      });
    }

    final sourceName = map['source']?.toString();
    var source = ContextBudgetSource.values.firstWhere((s) => s.name == sourceName, orElse: () => ContextBudgetSource.lastSend);
    if (source == ContextBudgetSource.none) {
      source = ContextBudgetSource.lastSend;
    }

    DateTime? at;
    final atRaw = map['assembledAt']?.toString();
    if (atRaw != null && atRaw.isNotEmpty) at = DateTime.tryParse(atRaw);

    final limitRaw = map['contextLimit'];
    final limit = limitRaw is num ? limitRaw.toInt() : int.tryParse('${limitRaw ?? ''}');

    return ContextViewerSnapshot(
      budget: budget,
      sections: sections,
      source: source,
      assembledAt: at,
      contextLimit: limit,
      innerLifeCueSent: map['innerLifeCueSent'] is bool ? map['innerLifeCueSent'] as bool : null,
      droppedMessages: dropped < 0 ? 0 : dropped,
    );
  }

  static ContextViewerSnapshot? fromJsonString(String? json) {
    if (json == null || json.isEmpty || json == '{}') return null;
    try {
      return tryParse(jsonDecode(json));
    } catch (_) {
      return null;
    }
  }

  static int estimateTokens(String text) {
    if (text.isEmpty) return 0;
    return (text.length / 4).ceil();
  }

  static void addLabeled({required Map<String, int> budget, required Map<String, String> sections, required String label, required String text}) {
    if (label.isEmpty || text.isEmpty) return;
    sections[label] = '${sections[label] ?? ''}$text';
    budget[label] = (budget[label] ?? 0) + estimateTokens(text);
  }
}

Map<String, int> scaleBudgetRows(Map<String, int> rows, int totalTokens) {
  if (rows.isEmpty || totalTokens <= 0) return rows;
  final estimated = rows.values.fold<int>(0, (a, b) => a + b);
  if (estimated <= 0) return rows;
  final exact = <String, double>{for (final e in rows.entries) e.key: e.value * totalTokens / estimated};
  final scaled = <String, int>{for (final e in exact.entries) e.key: e.value.floor()};
  var remainder = totalTokens - scaled.values.fold<int>(0, (a, b) => a + b);
  final byFraction = exact.keys.toList()..sort((a, b) => (exact[b]! - exact[b]!.floor()).compareTo(exact[a]! - exact[a]!.floor()));
  for (final key in byFraction) {
    if (remainder <= 0) break;
    scaled[key] = scaled[key]! + 1;
    remainder--;
  }
  for (final key in scaled.keys.toList()) {
    if (scaled[key]! <= 0 && rows[key]! > 0) scaled[key] = 1;
  }
  return scaled;
}

String droppedMessagesNote(int count) =>
    '$count older message${count == 1 ? '' : 's'} not sent — trimmed to fit '
    'the context.';

class ContextBudgetStore {
  Map<String, int> budget = {};
  Map<String, String> sections = const {};
  ContextBudgetSource source = ContextBudgetSource.none;
  DateTime? assembledAt;
  int droppedMessages = 0;

  ContextViewerSnapshot? _lastSendSticky;

  bool get isEmpty => budget.isEmpty;

  ContextViewerSnapshot? get lastSend => _lastSendSticky;

  void clear() {
    budget = {};
    sections = const {};
    source = ContextBudgetSource.none;
    assembledAt = null;
    droppedMessages = 0;
    _lastSendSticky = null;
  }

  static final _privateCue = RegExp(
    r'Underneath, there is also [a-z]+\. Keep the lead mood intact\. (?:Let it show only if natural\.|Keep it unspoken\. It may color a pause or small choice\.)',
  );

  void apply(ContextViewerSnapshot snap) {
    budget = Map<String, int>.from(snap.budget);
    // Never put private cues in the live or saved context inspector.
    sections = snap.sections.map((key, value) => MapEntry(key, value.replaceAll(_privateCue, '')));
    source = snap.source;
    assembledAt = snap.assembledAt ?? DateTime.now();
    droppedMessages = snap.droppedMessages;
    if (snap.source == ContextBudgetSource.lastSend && !snap.isEmpty) {
      _lastSendSticky = ContextViewerSnapshot(
        budget: Map<String, int>.from(snap.budget),
        sections: Map<String, String>.from(sections),
        source: ContextBudgetSource.lastSend,
        assembledAt: assembledAt,
        contextLimit: snap.contextLimit,
        innerLifeCueSent: snap.innerLifeCueSent,
        droppedMessages: snap.droppedMessages,
      );
    }
  }

  void recordLastSend({required Map<String, int> budgetMap, required Map<String, String> sectionMap, int? contextLimit, int droppedMessages = 0, bool innerLifeCueSent = false}) {
    apply(
      ContextViewerSnapshot(
        innerLifeCueSent: innerLifeCueSent,
        budget: budgetMap,
        sections: sectionMap,
        source: ContextBudgetSource.lastSend,
        assembledAt: DateTime.now(),
        contextLimit: contextLimit,
        droppedMessages: droppedMessages,
      ),
    );
  }

  String? persistJson({int? contextLimit}) {
    final sticky = source == ContextBudgetSource.lastSend && budget.isNotEmpty
        ? ContextViewerSnapshot(
            innerLifeCueSent: _lastSendSticky?.innerLifeCueSent,
            budget: Map<String, int>.from(budget),
            sections: Map<String, String>.from(sections),
            source: ContextBudgetSource.lastSend,
            assembledAt: assembledAt,
            contextLimit: contextLimit,
            droppedMessages: droppedMessages,
          )
        : _lastSendSticky;
    if (sticky == null || sticky.isEmpty) return null;
    return sticky.toJsonString();
  }

  void loadFromJson(String? json) {
    final snap = ContextViewerSnapshot.fromJsonString(json);
    if (snap == null || snap.isEmpty) {
      clear();
      return;
    }
    apply(
      ContextViewerSnapshot(
        innerLifeCueSent: snap.innerLifeCueSent,
        budget: snap.budget,
        sections: snap.sections,
        source: ContextBudgetSource.lastSend,
        assembledAt: snap.assembledAt,
        contextLimit: snap.contextLimit,
        droppedMessages: snap.droppedMessages,
      ),
    );
  }
}

class ContextBudgetEstimateInput {
  final String userName;
  final String userPersonaText;
  final String systemPrompt;
  final String identityBlock;
  final String personaBlock;
  final String speakerCard;
  final String scenario;
  final String examples;
  final String postHistory;
  final String authorNote;

  final bool isScenario;

  final List<String> historyLines;
  final int contextLimit;

  final int reserveTokens;

  final int trimChunk;

  final int overflowStart;

  const ContextBudgetEstimateInput({
    this.userName = 'User',
    this.userPersonaText = '',
    this.systemPrompt = '',
    this.identityBlock = '',
    this.personaBlock = '',
    this.speakerCard = '',
    this.scenario = '',
    this.examples = '',
    this.postHistory = '',
    this.authorNote = '',
    this.isScenario = false,
    this.historyLines = const [],
    this.contextLimit = 0,
    this.reserveTokens = 0,
    this.trimChunk = 1,
    this.overflowStart = 0,
  });
}

({List<String> kept, int dropped}) fitHistoryEstimate(List<String> lines, {required int budget, int trimChunk = 1, int overflowStart = 0}) {
  if (budget <= 0) {
    final start = overflowStart.clamp(0, lines.length);
    return (kept: lines.sublist(start), dropped: start);
  }
  var used = 0;
  var dropped = 0;
  var anyKept = false;
  for (var i = lines.length - 1; i >= 0; i--) {
    if (lines[i].isEmpty) continue;
    final tokens = ContextViewerSnapshot.estimateTokens(lines[i]);
    if (used + tokens > budget && anyKept) {
      dropped = i + 1;
      break;
    }
    used += tokens;
    anyKept = true;
  }
  if (dropped > 0 && trimChunk > 1) {
    final rounded = ((dropped + trimChunk - 1) ~/ trimChunk) * trimChunk;
    dropped = rounded.clamp(dropped, lines.length - 1);
  }
  return (kept: lines.sublist(dropped), dropped: dropped);
}

ContextViewerSnapshot buildContextBudgetEstimate(ContextBudgetEstimateInput input) {
  final budget = <String, int>{};
  final sections = <String, String>{};

  void add(String label, String text) {
    ContextViewerSnapshot.addLabeled(budget: budget, sections: sections, label: label, text: text);
  }

  if (input.userPersonaText.trim().isNotEmpty) {
    add('Persona', 'User (${input.userName}): ${input.userPersonaText.trim()}\n');
  }
  if (input.systemPrompt.trim().isNotEmpty) {
    add('System Prompt', input.systemPrompt);
  }
  if (input.identityBlock.trim().isNotEmpty) {
    add('System Prompt', input.identityBlock);
  }
  if (input.personaBlock.trim().isNotEmpty) {
    add('Persona', input.personaBlock);
  }
  if (input.speakerCard.trim().isNotEmpty) {
    add('Speaker Card', input.speakerCard);
  }
  if (input.scenario.trim().isNotEmpty) add('Scenario', input.scenario);
  if (input.examples.trim().isNotEmpty) add('Examples', input.examples);
  if (input.postHistory.trim().isNotEmpty) {
    add('Post-History', input.postHistory);
  }
  if (input.isScenario) {
    add("Author's Note", input.authorNote);
  } else if (input.authorNote.trim().isNotEmpty) {
    add('Post-History', 'Author note: ${input.authorNote.trim()}\n');
  }

  var history = input.historyLines;
  var dropped = 0;
  var marked = false;
  if (input.contextLimit > 0) {
    var fixed = budget.values.fold<int>(0, (a, b) => a + b);
    if (input.isScenario && history.isNotEmpty) {
      final latest = history.skip(input.overflowStart).join('\n');
      final latestTokens = ContextViewerSnapshot.estimateTokens(latest);
      if (fixed + latestTokens + input.reserveTokens > input.contextLimit) {
        fixed -= budget.remove('Examples') ?? 0;
        sections.remove('Examples');
      }
    }
    final room = input.contextLimit - fixed - input.reserveTokens;
    final fit = fitHistoryEstimate(history, budget: room, trimChunk: input.trimChunk, overflowStart: input.overflowStart);
    history = fit.kept;
    dropped = fit.dropped;
    marked = room > 0 && dropped > 0;
  }
  final shown = [if (marked) kHistoryTruncatedMarker, ...history.where((l) => l.isNotEmpty)];
  if (shown.isNotEmpty) add('Chat History', '${shown.join('\n')}\n');

  return ContextViewerSnapshot(
    budget: budget,
    sections: sections,
    source: ContextBudgetSource.estimate,
    assembledAt: DateTime.now(),
    contextLimit: input.contextLimit,
    droppedMessages: dropped,
  );
}
