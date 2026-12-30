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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'doors/turn/speaker_history.dart';

import 'package:front_porch_ai/database/database.dart' show JournalMemoryData;
import 'package:front_porch_ai/services/chat/journal_store.dart';

import 'promise_debt_service/promise_ledger_applier.dart';

class OpenPromise {
  final String cardId;
  final String text;

  final String party;

  final String status;

  final int? storyDay;

  final String? sourceMessageIds;
  final String? metadata;

  const OpenPromise({
    required this.cardId,
    required this.text,
    required this.party,
    required this.status,
    this.storyDay,
    this.sourceMessageIds,
    this.metadata,
  });
}

sealed class PromiseVerdict {
  const PromiseVerdict();
}

class PromiseNone extends PromiseVerdict {
  const PromiseNone();
}

class PromiseNew extends PromiseVerdict {
  final String party; // user | char
  final String text;
  const PromiseNew({required this.party, required this.text});
}

class PromiseResolved extends PromiseVerdict {
  final int index; // 1-based into the open list shown to the model
  final bool kept;
  const PromiseResolved({required this.index, required this.kept});
}

class PromiseDebtService {
  final JournalStore journalStore;
  final Future<String?> Function(String prompt) fireEval;
  final int Function() getMaxCards;
  final void Function(int delta)? applyTrustDelta;
  final void Function(int delta)? applyBondDelta;
  final Future<void> Function(String sessionId, String characterId, int trustDelta, int bondDelta)? applyDeltas;

  final VoidCallback? onSalienceKick;
  final VoidCallback? onCacheWarmed;

  PromiseDebtService({
    required this.journalStore,
    required this.fireEval,
    required this.getMaxCards,
    this.applyTrustDelta,
    this.applyBondDelta,
    this.applyDeltas,
    this.onSalienceKick,
    this.onCacheWarmed,
  });

  late final PromiseLedgerApplier _ledger = PromiseLedgerApplier(
    journalStore: journalStore,
    getMaxCards: getMaxCards,
    applyDeltas: applyDeltas ?? (_, _, trust, bond) async {
      if (trust != 0) applyTrustDelta?.call(trust);
      applyBondDelta?.call(bond);
    },
    refreshOpen: listOpen,
    markLedgerActivity: _markLedgerActivity,
    onSalienceKick: onSalienceKick,
    onCacheWarmed: onCacheWarmed,
  );

  static const int kMaxOpen = 3;
  static const int kMaxTextChars = 120;

  static const int kKeptUserTrust = 12;
  static const int kKeptUserBond = 6;
  static const int kBrokenUserTrust = -22; // arms trust-repair window
  static const int kBrokenUserBond = -10;
  static const int kKeptCharBond = 5;
  static const int kBrokenCharBond = -8;

  final Map<String, List<OpenPromise>> _openCache = {};
  final Set<String> _warming = {};

  static const int kFreshBuilds = 2;
  static const int kReminderEvery = 5;
  final Map<String, int> _injectCountdown = {};

  bool shouldInjectNow(String sessionId, String characterId) {
    final key = '$sessionId|$characterId';
    final c = _injectCountdown[key] ?? 0;
    if (c <= 0) {
      _injectCountdown[key] = c < 0 ? c + 1 : kReminderEvery - 1;
      return true;
    }
    _injectCountdown[key] = c - 1;
    return false;
  }

  void _markLedgerActivity(String sessionId, String characterId) => _injectCountdown['$sessionId|$characterId'] = -(kFreshBuilds - 1);

  // Projection lives only for the active turn. Never shrink the underlying
  // ledger: a different swipe can make a hidden commitment visible again.
  SpeakerHistory? promptView;

  void refreshPromptLedger(SpeakerHistory view, List<JournalMemoryData> cards) {
    // An edit can retire a card and reuse its numeric position. Reconcile
    // against the same live rows the Journal is projecting on this turn.
    if (view == promptView) _readOpen(view.sessionId, view.speakerId, cards);
  }

  List<OpenPromise>? cachedOpen(String sessionId, String characterId) {
    final all = _openCache['$sessionId|$characterId'];
    final view = promptView;
    if (view == null || all == null) return all;
    if (sessionId != view.sessionId || characterId != view.speakerId) return const [];
    return [
      for (final p in all)
        if (view.citationsVisible(p.sourceMessageIds, p.metadata)) p,
    ];
  }

  void ensureCacheWarm(String sessionId, String characterId) {
    final key = '$sessionId|$characterId';
    if (_openCache.containsKey(key) || _warming.contains(key)) return;
    _warming.add(key);
    listOpen(sessionId, characterId).whenComplete(() {
      _warming.remove(key);
      onCacheWarmed?.call();
    });
  }

  static Map<String, dynamic> metaOf(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final d = jsonDecode(raw);
      return d is Map<String, dynamic> ? Map<String, dynamic>.from(d) : const {};
    } catch (_) {
      return const {};
    }
  }

  static bool warrantsEval(String recentText, {required bool hasOpen}) {
    if (hasOpen) return true;
    final t = recentText.toLowerCase();
    if (t.trim().isEmpty) return false;
    return RegExp(
      r"\b("
      r"promise|promised|promising|"
      r"swear|swore|sworn|"
      r"vow|vowed|"
      r"i will|i'll|i won't|i will not|"
      r"you will|you'll|you won't|"
      r"give you my word|my word|"
      r"trust me|"
      r"i said i(?:'d| would)|you said you(?:'d| would)|"
      r"you promised|i promised"
      r")\b",
      caseSensitive: false,
    ).hasMatch(t);
  }

  static bool isDuplicatePromise(String candidate, Iterable<String> existing) {
    const stop = {'promised', 'promise', 'word', 'their', 'they', 'will'};
    Set<String> toks(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s]'), ' ').split(RegExp(r'\s+')).where((w) => w.length > 2 && !stop.contains(w)).toSet();
    final c = toks(candidate);
    if (c.isEmpty) return false;
    for (final e in existing) {
      final t = toks(e);
      if (t.isEmpty) continue;
      final inter = c.intersection(t).length;
      final smaller = c.length < t.length ? c.length : t.length;
      if (inter / smaller >= 0.6) return true;
    }
    return false;
  }

  static PromiseVerdict parseVerdict(String? raw, {required int openCount}) {
    if (raw == null) return const PromiseNone();
    final line = raw.trim().split(RegExp(r'[\r\n]+')).map((s) => s.trim()).firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (line.isEmpty) return const PromiseNone();
    final upper = line.toUpperCase();
    if (upper.startsWith('NONE') || upper == 'N/A' || upper == 'NA') {
      return const PromiseNone();
    }

    final newM = RegExp(r'^NEW\s+(user|char|character)\s*[:\-—]?\s*(.+)$', caseSensitive: false).firstMatch(line);
    if (newM != null) {
      final partyRaw = newM.group(1)!.toLowerCase();
      final party = partyRaw == 'user' ? 'user' : 'char';
      var text = newM.group(2)!.trim();
      text = text.replaceAll(RegExp(r'^["“”]+|["“”]+$'), '');
      if (text.length > kMaxTextChars) {
        text = '${text.substring(0, kMaxTextChars).trimRight()}…';
      }
      if (text.isEmpty) return const PromiseNone();
      return PromiseNew(party: party, text: text);
    }

    final resM = RegExp(r'^(KEPT|BROKEN|BROKE|HONORED|FULFILLED)\s*[:\-—]?\s*(\d+)\b', caseSensitive: false).firstMatch(line);
    if (resM != null) {
      final idx = int.tryParse(resM.group(2)!);
      if (idx == null || idx < 1 || idx > openCount) return const PromiseNone();
      final verb = resM.group(1)!.toUpperCase();
      final kept = verb == 'KEPT' || verb == 'HONORED' || verb == 'FULFILLED';
      return PromiseResolved(index: idx, kept: kept);
    }
    return const PromiseNone();
  }

  Future<List<OpenPromise>> listOpen(String sessionId, String characterId) async {
    return _readOpen(sessionId, characterId, await journalStore.cardsFor(sessionId, characterId));
  }

  List<OpenPromise> _readOpen(String sessionId, String characterId, List<JournalMemoryData> cards) {
    final out = <OpenPromise>[];
    for (final card in cards) {
      final meta = metaOf(card.metadata);
      if (meta['kind'] != 'promise') continue;
      final status = (meta['status'] as String?) ?? 'open';
      if (status != 'open') continue;
      final party = (meta['party'] as String?) ?? 'user';
      final desc = meta['description'];
      out.add(
        OpenPromise(
          cardId: card.id,
          sourceMessageIds: card.sourceMessageIds,
          metadata: card.metadata,
          text: desc is String && desc.isNotEmpty ? desc : card.content,
          party: party == 'char' ? 'char' : 'user',
          status: 'open',
          storyDay: JournalStore.stampOf(card).$1,
        ),
      );
    }
    _openCache['$sessionId|$characterId'] = out;
    return out;
  }

  Future<void> evaluateTurn({
    required String sessionId,
    required String characterId,
    required String characterName,
    required String userName,
    required String recentExchange,
    bool Function(String?, String?)? visible,
    int? receiptPosition,
    int? storyDay,
    String? storyClock,
  }) async {
    try {
      final cards = await journalStore.cardsFor(sessionId, characterId);
      final allOpen = _readOpen(sessionId, characterId, cards);
      final allowed = visible == null ? null : {
        for (final card in cards)
          if (metaOf(card.metadata)['kind'] == 'promise' && visible(card.sourceMessageIds, card.metadata)) card.id,
      };
      // Keep the full ledger cached and capped. Verdict indices refer
      // only to the visible subset actually numbered in this request.
      final open = allowed == null ? allOpen : allOpen.where((p) => allowed.contains(p.cardId)).toList();
      if (!warrantsEval(recentExchange, hasOpen: open.isNotEmpty)) return;

      final numbered = open.isEmpty
          ? '(none)'
          : [
              for (var i = 0; i < open.length; i++)
                '${i + 1}. [${open[i].party == 'user' ? userName : characterName}] '
                    '${open[i].text}',
            ].join('\n');

      final settled = <String>[];
      for (final card in cards) {
        if (allowed != null && !allowed.contains(card.id)) continue;
        final meta = metaOf(card.metadata);
        if (meta['kind'] != 'promise') continue;
        if ((meta['status'] as String?) == 'open') continue;
        final desc = meta['description'];
        settled.add(desc is String && desc.isNotEmpty ? desc : card.content);
      }
      final settledBlock = settled.isEmpty
          ? ''
          : '\nAlready settled — do NOT report these as new:\n'
                '${settled.reversed.take(5).map((s) => '- $s').join('\n')}\n';

      final raw = await fireEval(
        'You track PROMISES and commitments between $characterName and '
        '$userName — things someone gave their word about, not casual plans.\n\n'
        'Open commitments (character diary):\n$numbered\n$settledBlock\n'
        'Recent exchange:\n$recentExchange\n\n'
        'Did this exchange create ONE clear new commitment, or clearly keep/'
        'break ONE open commitment above?\n'
        'A listed commitment being carried out IN this exchange — the '
        'promised thing actually happening or being delivered — counts as '
        'KEPT even if nobody says the word "promise".\n'
        'Strict: most turns do NOTHING. Vague plans, flirting, "maybe later", '
        'and ordinary politeness are NONE.\n'
        'Answer with EXACTLY one line, nothing else:\n'
        '  NONE\n'
        '  NEW user <short description of what $userName promised>\n'
        '  NEW char <short description of what $characterName promised>\n'
        '  KEPT <number from the open list>\n'
        '  BROKEN <number from the open list>\n',
      );

      final verdict = parseVerdict(raw, openCount: open.length);
      switch (verdict) {
        case PromiseNone():
          return;
        case PromiseNew(:final party, :final text):
          if (allOpen.length >= kMaxOpen) {
            debugPrint('[PromiseDebt] at cap ($kMaxOpen open) — skip NEW');
            return;
          }
          if (isDuplicatePromise(text, [for (final p in open) p.text, ...settled])) {
            debugPrint('[PromiseDebt] duplicate of an existing card — skip');
            return;
          }
          await _ledger.plantOpen(
            sessionId: sessionId,
            characterId: characterId,
            characterName: characterName,
            userName: userName,
            party: party,
            text: text,
            receiptPosition: receiptPosition,
            storyDay: storyDay,
            storyClock: storyClock,
          );
        case PromiseResolved(:final index, :final kept):
          final item = open[index - 1];
          await _ledger.resolve(
            sessionId: sessionId,
            characterId: characterId,
            item: item,
            kept: kept,
            storyDay: storyDay,
            storyClock: storyClock,
            receiptPosition: receiptPosition,
          );
      }
    } catch (e) {
      debugPrint('[PromiseDebt] evaluateTurn skipped: $e');
    }
  }

  Future<bool> resolveManually({
    required String sessionId,
    required String characterId,
    required String cardId,
    required bool kept,
    int? storyDay,
    String? storyClock,
  }) async {
    final open = await listOpen(sessionId, characterId);
    for (final item in open) {
      if (item.cardId != cardId) continue;
      await _ledger.resolve(sessionId: sessionId, characterId: characterId, item: item, kept: kept, storyDay: storyDay, storyClock: storyClock);
      return true;
    }
    return false;
  }
}
