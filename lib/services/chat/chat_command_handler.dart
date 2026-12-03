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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/director/director.dart';
import 'package:front_porch_ai/services/chat/lookup_force.dart';
import 'package:front_porch_ai/services/chat/time_skip/skip_tag.dart';

import 'chat_command_handler/chat_command_handler.dart';

export 'chat_command_handler/slash_command_catalog.dart';

class GuestMintResult {
  const GuestMintResult.success(this.card) : error = null;
  const GuestMintResult.failure(this.error) : card = null;

  final CharacterCard? card;
  final String? error;

  bool get ok => card != null;
}

class ChatCommandHandler {
  ChatCommandHandler({
    required void Function(String? label) setExpression,
    required bool Function() activeCharacterIsSet,
    required List<CharacterCard> Function() getSceneGuestCards,
    required void Function(String? guestName) setPendingGuestDeparture,
    required void Function(String message) onSystemMessage,
    required Future<void> Function() generatePrimaryTurn,
    required Future<void> Function(String name, String concept) createGuest,
    required Future<void> Function(CharacterCard guest) exitGuest,
    required List<CharacterCard> Function() getJoinableCharacters,
    required Future<void> Function(CharacterCard guest) joinGuest,
    required Future<void> Function(CharacterCard character) joinFull,
    required Future<void> Function() promoteScene,
    required void Function(String initialFilter, bool full) requestGuestPicker,
    required Future<bool> Function() runCastScan,
    required Future<void> Function(CharacterCard guest) speakGuest,
    required void Function(CharacterCard guest) armExitUndo,
    required List<CharacterCard> Function() getGroupMembers,
    required List<CharacterCard> Function() getGroupJoinableCharacters,
    required Future<bool> Function(CharacterCard member) removeGroupMember,
    required Future<void> Function(CharacterCard member) speakGroupMember,
    required bool Function() isGroupTurnOrderRandom,
    required Future<void> Function(bool random, List<CharacterCard>? customOrder) setGroupTurnOrder,
    required ({bool enabled, int maxMessages, int intervalSeconds}) Function(
      bool enabled,
      int? maxMessages,
      int? intervalSeconds,
    )
    configureAfk,
    required Future<void> Function(String args) generateImage,
    CharacterCard? Function()? getHostCharacter,
    bool Function()? isTurnBusy,
    DirectorCommands? director,
  }) : _setExpression = setExpression,
       _activeCharacterIsSet = activeCharacterIsSet,
       _onSystemMessage = onSystemMessage,
       _runCastScan = runCastScan,
       _getGroupMembers = getGroupMembers,
       _isGroupTurnOrderRandom = isGroupTurnOrderRandom,
       _setGroupTurnOrder = setGroupTurnOrder,
       _configureAfk = configureAfk,
       _generateImage = generateImage,
       _director = director,
       _guest = SceneGuestCommands(
         activeCharacterIsSet: activeCharacterIsSet,
         getSceneGuestCards: getSceneGuestCards,
         setPendingGuestDeparture: setPendingGuestDeparture,
         onSystemMessage: onSystemMessage,
         generatePrimaryTurn: generatePrimaryTurn,
         createGuest: createGuest,
         exitGuest: exitGuest,
         getJoinableCharacters: getJoinableCharacters,
         joinGuest: joinGuest,
         joinFull: joinFull,
         promoteScene: promoteScene,
         requestGuestPicker: requestGuestPicker,
         speakGuest: speakGuest,
         armExitUndo: armExitUndo,
         getGroupMembers: getGroupMembers,
         getGroupJoinableCharacters: getGroupJoinableCharacters,
         removeGroupMember: removeGroupMember,
         speakGroupMember: speakGroupMember,
         getHostCharacter: getHostCharacter,
         isTurnBusy: isTurnBusy,
       );

  final void Function(String? label) _setExpression;
  final bool Function() _activeCharacterIsSet;
  final void Function(String message) _onSystemMessage;
  final Future<bool> Function() _runCastScan;
  final List<CharacterCard> Function() _getGroupMembers;
  final bool Function() _isGroupTurnOrderRandom;
  final Future<void> Function(bool random, List<CharacterCard>? customOrder) _setGroupTurnOrder;
  final ({bool enabled, int maxMessages, int intervalSeconds}) Function(
    bool enabled,
    int? maxMessages,
    int? intervalSeconds,
  )
  _configureAfk;
  final Future<void> Function(String args) _generateImage;

  final SceneGuestCommands _guest;
  final DirectorCommands? _director;

  static const List<SlashCommandInfo> commands = kSlashCommands;

  Future<bool> handle(String rawInput) async {
    final trimmed = rawInput.trim();
    if (!trimmed.startsWith('/')) return false;

    final body = trimmed.substring(1);
    final spaceIdx = body.indexOf(RegExp(r'\s'));
    final command = (spaceIdx < 0 ? body : body.substring(0, spaceIdx)).toLowerCase();
    final args = spaceIdx < 0 ? '' : body.substring(spaceIdx + 1).trim();

    if (await _director?.tryHandle(command, args) ?? false) return true;
    switch (command) {
      case 'director': // only when no DirectorCommands was wired in
      case 'whisper':
      case 'goal':
      case 'narrate':
        _onSystemMessage('⚠ Director Mode isn\'t available here.');
        return true;

      case 'expression-set':
      case 'expression':
        _setExpression(args.isNotEmpty ? args.toLowerCase() : null);
        return true;

      case 'expression-clear':
        _setExpression(null);
        return true;

      case 'create':
        await _guest.handleCreate(args);
        return true;

      case 'join':
        await _guest.handleJoin(args);
        return true;

      case 'promote':
        await _guest.handlePromote(args);
        return true;

      case 'speak':
      case 'turn':
        await _guest.handleSpeak(args);
        return true;

      case 'scan':
      case 'detect':
        if (!_activeCharacterIsSet() && _getGroupMembers().isEmpty) {
          _onSystemMessage('⚠ Open a chat first to scan the scene.');
          return true;
        }
        _onSystemMessage('🔍 Scanning the scene for a recurring character…');
        if (!await _runCastScan()) {
          _onSystemMessage('No new recurring character was found to add.');
        }
        return true;

      case 'exit':
        await _guest.handleExit(args);
        return true;

      case 'turnorder':
      case 'turn-order':
        await _handleTurnOrder(args);
        return true;

      case 'afk':
        _handleAfk(args);
        return true;

      case 'search':
      case 'wiki':
        _onSystemMessage('⚠ $kLookupForceUsage');
        return true;

      case 'skip':
        _onSystemMessage('⚠ $kSkipTagUsage');
        return true;

      case 'image':
      case 'img':
      case 'sd':
      case 'imagine':
        await _generateImage(args);
        return true;

      default:
        return false; // unknown command — caller sends as a normal message
    }
  }

  Future<void> _handleTurnOrder(String args) async {
    final members = _getGroupMembers();
    if (members.isEmpty) {
      _onSystemMessage('⚠ Turn order only applies inside a group chat.');
      return;
    }
    final order = members.map((m) => m.name).join(' → ');
    final spec = args.trim();

    if (spec.isEmpty) {
      final mode = _isGroupTurnOrderRandom() ? 'random' : 'round-robin';
      _onSystemMessage(
        'Turn order: $mode. Current rotation: $order.\n'
        'Change it with /turnorder random, /turnorder roundrobin, or '
        '/turnorder <name>, you, <name>, … for an explicit order '
        '(include "you" to mark your own slot).',
      );
      return;
    }

    final lower = spec.toLowerCase();
    if (lower == 'random' || lower == 'rand' || lower == 'shuffle') {
      await _setGroupTurnOrder(true, null);
      _onSystemMessage('🔀 Turn order set to random.');
      return;
    }
    if (lower == 'roundrobin' || lower == 'round-robin' || lower == 'rr' || lower == 'fixed' || lower == 'sequential') {
      await _setGroupTurnOrder(false, null);
      _onSystemMessage('🔁 Turn order set to round-robin: $order.');
      return;
    }

    final raw = spec.contains(',') ? spec.split(',') : spec.split(RegExp(r'\s+'));
    final wanted = raw.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

    final ordered = <CharacterCard>[]; // the AI character rotation
    final displayOrder = <String>[]; // includes a 'you' marker for the message
    final used = <String>{};
    bool userPlaced = false;
    for (final w in wanted) {
      final token = w.replaceAll(RegExp(r'[{}]'), '').trim().toLowerCase();
      if (token == 'you' || token == 'user' || token == 'me') {
        userPlaced = true;
        displayOrder.add('you');
        continue;
      }
      final lw = w.toLowerCase();
      CharacterCard? match;
      for (final m in members) {
        if (m.name.toLowerCase() == lw && !used.contains(m.name)) {
          match = m;
          break;
        }
      }
      if (match == null) {
        for (final m in members) {
          if (m.name.toLowerCase().contains(lw) && !used.contains(m.name)) {
            match = m;
            break;
          }
        }
      }
      if (match == null) {
        _onSystemMessage(
          '⚠ No group member matches "$w". Members: '
          '${members.map((m) => m.name).join(', ')} (use "you" for your own slot).',
        );
        return;
      }
      ordered.add(match);
      displayOrder.add(match.name);
      used.add(match.name);
    }
    if (ordered.isEmpty) {
      _onSystemMessage('⚠ Name at least one character for the turn order.');
      return;
    }
    for (final m in members) {
      if (!used.contains(m.name)) {
        ordered.add(m);
        displayOrder.add(m.name);
      }
    }
    await _setGroupTurnOrder(false, ordered);
    _onSystemMessage(
      '🔁 Turn order set to: ${displayOrder.join(' → ')} (this session).'
      '${userPlaced ? ' You take your turn by typing.' : ''}',
    );
  }

  void _handleAfk(String args) {
    final tokens = args.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    if (tokens.isNotEmpty && const {'off', 'stop', 'disable', 'end', '0'}.contains(tokens.first.toLowerCase())) {
      _configureAfk(false, null, null);
      _onSystemMessage('💤 AFK auto-responses off.');
      return;
    }

    const usage = 'Usage: /afk [off] [--messages N] [--time 5m].';
    int? messages;
    int? seconds;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i].toLowerCase();
      if (t == '--messages' || t == '--message' || t == '-m' || t == '--msgs') {
        final v = i + 1 < tokens.length ? tokens[++i] : '';
        final n = int.tryParse(v);
        if (n == null) {
          _onSystemMessage('⚠ /afk: "$v" is not a number of messages. $usage');
          return;
        }
        messages = n.clamp(1, 10).toInt();
      } else if (t == '--time' || t == '--interval' || t == '-t') {
        final v = i + 1 < tokens.length ? tokens[++i] : '';
        final m = RegExp(r'^(\d+)(s|sec|secs|m|min|mins)?$').firstMatch(v);
        if (m == null) {
          _onSystemMessage('⚠ /afk: "$v" is not a valid time (try 90s or 5m). $usage');
          return;
        }
        var sec = int.parse(m.group(1)!);
        if ((m.group(2) ?? 's').startsWith('m')) sec *= 60;
        seconds = sec.clamp(30, 300).toInt();
      } else {
        _onSystemMessage('⚠ /afk: unrecognized "${tokens[i]}". $usage');
        return;
      }
    }

    final r = _configureAfk(true, messages, seconds);
    final iv = r.intervalSeconds;
    final ivStr = iv % 60 == 0 ? '${iv ~/ 60} min' : '${iv}s';
    _onSystemMessage(
      '💤 AFK on — up to ${r.maxMessages} '
      'message${r.maxMessages == 1 ? '' : 's'}, one every $ivStr. '
      'Step away and I\'ll keep the scene alive; type anything to stop.',
    );
  }
}
