// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math';

import 'package:intl/intl.dart';

class MacroContext {
  final String? userName;
  final String? characterName;
  final String? chatId;
  final String? characterId;

  final String? description;
  final String? personality;
  final String? scenario;

  final String? userPersona;

  final List<String>? groupMemberNames;

  final String? lastMessage;
  final String? lastUserMessage;
  final String? lastCharMessage;

  final Duration? idleDuration;

  final String? Function(String name)? getLocalVar;
  final void Function(String name, String value)? setLocalVar;
  final String? Function(String name)? getGlobalVar;
  final void Function(String name, String value)? setGlobalVar;

  const MacroContext({
    this.userName,
    this.characterName,
    this.chatId,
    this.characterId,
    this.description,
    this.personality,
    this.scenario,
    this.userPersona,
    this.groupMemberNames,
    this.lastMessage,
    this.lastUserMessage,
    this.lastCharMessage,
    this.idleDuration,
    this.getLocalVar,
    this.setLocalVar,
    this.getGlobalVar,
    this.setGlobalVar,
  });

  MacroContext withScenario(String scenario) => MacroContext(
    userName: userName,
    characterName: characterName,
    chatId: chatId,
    characterId: characterId,
    description: description,
    personality: personality,
    scenario: scenario,
    userPersona: userPersona,
    groupMemberNames: groupMemberNames,
    lastMessage: lastMessage,
    lastUserMessage: lastUserMessage,
    lastCharMessage: lastCharMessage,
    idleDuration: idleDuration,
    getLocalVar: getLocalVar,
    setLocalVar: setLocalVar,
    getGlobalVar: getGlobalVar,
    setGlobalVar: setGlobalVar,
  );
}

class _MacroEntry {
  final String name;
  final String Function(List<String> args, MacroContext ctx) fn;
  const _MacroEntry({required this.name, required this.fn});
}

class MacroResolver {
  final Map<String, _MacroEntry> _registry = {};
  bool _defaultsRegistered = false;
  int _pickCounter = 0;

  static final _commentPattern = RegExp(r'\{\{//.*?\}\}');
  static final _escapePattern = RegExp(r'\\\{\{');
  static final _macroPattern = RegExp(r'\{\{(\w+)(?:(::?)(.+?))?\}\}');
  static final _rollMacroPattern = RegExp(r'\{\{roll[\s:]+([^}]+)\}\}', caseSensitive: false);
  static final _rollPattern = RegExp(r'^(\d+)d(\d+)([+-]\d+)?$');
  static final _timeUtcPattern = RegExp(r'\{\{time_UTC([+-]\d+)\}\}', caseSensitive: false);
  static final _trimPattern = RegExp(r'[ \t]*\n?[ \t]*\{\{trim\}\}[ \t]*\n?[ \t]*', caseSensitive: false);
  static final _unescapedComma = RegExp(r'(?<!\\),');
  static final _rng = Random();

  MacroResolver() {
    _ensureDefaults();
  }

  String resolveOpening(String text, {required String character, required String user}) =>
      resolve(text, MacroContext(characterName: character, userName: user), section: 'firstMessage');

  void _ensureDefaults() {
    if (_defaultsRegistered) return;
    _defaultsRegistered = true;

    register('user', (args, ctx) => ctx.userName ?? '');
    register('char', (args, ctx) => ctx.characterName ?? '');

    register('newline', (args, ctx) {
      final n = args.isNotEmpty ? int.tryParse(args[0]) ?? 1 : 1;
      return '\n' * n.clamp(1, 100);
    });
    register('space', (args, ctx) {
      final n = args.isNotEmpty ? int.tryParse(args[0]) ?? 1 : 1;
      return ' ' * n.clamp(1, 100);
    });
    register('noop', (args, ctx) => '');
    register('random', (args, ctx) {
      if (args.isEmpty) return '';
      return args[_rng.nextInt(args.length)];
    });
    register('time', (args, ctx) {
      if (args.isNotEmpty) {
        final m = RegExp(r'^UTC([+-]\d+)$', caseSensitive: false).firstMatch(args[0].trim());
        if (m != null) {
          final offset = int.tryParse(m.group(1)!) ?? 0;
          return DateFormat('HH:mm').format(DateTime.now().toUtc().add(Duration(hours: offset)));
        }
      }
      return DateFormat('HH:mm').format(DateTime.now());
    });
    register('reverse', (args, ctx) {
      final text = args.join('::');
      return String.fromCharCodes(text.runes.toList().reversed);
    });
    register('banned', (args, ctx) => '');
    register('datetimeformat', (args, ctx) {
      if (args.isEmpty) return '';
      final fmt = _momentToIcu(args.join('::'));
      try {
        return DateFormat(fmt).format(DateTime.now());
      } catch (_) {
        return '';
      }
    });
    register('timediff', (args, ctx) {
      if (args.length < 2) return '';
      final a = DateTime.tryParse(args[0].trim());
      final b = DateTime.tryParse(args[1].trim());
      if (a == null || b == null) return '';
      return _humanizeDuration(a.difference(b).abs());
    });
    register('date', (args, ctx) => DateFormat('yyyy-MM-dd').format(DateTime.now()));
    register('weekday', (args, ctx) => DateFormat('EEEE').format(DateTime.now()));
    register('isotime', (args, ctx) {
      final iso = DateTime.now().toIso8601String();
      return iso.split('T')[1].split('.').first;
    });
    register('isodate', (args, ctx) {
      return DateTime.now().toIso8601String().split('T')[0];
    });
  }

  void register(String name, String Function(List<String> args, MacroContext ctx) fn) {
    _registry[name.toLowerCase()] = _MacroEntry(name: name, fn: fn);
  }

  String resolve(String text, MacroContext context, {String section = ''}) {
    if (text.isEmpty) return text;

    _pickCounter = 0;
    var result = text;

    result = result.replaceAll(_escapePattern, '\x00');

    result = result.replaceAll(_commentPattern, '');

    final charName = context.characterName ?? '';
    final userName = context.userName ?? '';
    result = result.replaceAll(RegExp(r'<char>', caseSensitive: false), charName);
    result = result.replaceAll(RegExp(r'<user>', caseSensitive: false), userName);

    result = result.replaceAllMapped(_rollMacroPattern, (m) {
      var formula = m.group(1)!.trim().toLowerCase();
      if (RegExp(r'^\d+$').hasMatch(formula)) formula = '1d$formula';
      if (formula.startsWith('d')) formula = '1$formula';
      final rm = _rollPattern.firstMatch(formula);
      if (rm == null) return m.group(0)!;
      final count = int.parse(rm.group(1)!);
      final sides = int.parse(rm.group(2)!);
      final mod = int.tryParse(rm.group(3) ?? '') ?? 0;
      if (sides < 1 || count < 1 || count > 1000) return m.group(0)!;
      var total = 0;
      for (var i = 0; i < count; i++) {
        total += _rng.nextInt(sides) + 1;
      }
      return (total + mod).toString();
    });

    result = result.replaceAllMapped(_macroPattern, (m) {
      final name = m.group(1)!.toLowerCase();
      final sep = m.group(2);
      final argsStr = m.group(3);
      final args = _splitArgs(name, sep, argsStr);

      if (name == 'pick') {
        final seedKey = '${context.chatId}_${context.characterId}_${section}_$_pickCounter';
        _pickCounter++;
        final h = seedKey.hashCode.abs();
        return args.isEmpty ? '' : args[h % args.length];
      }

      final varResult = _varMacro(name, args, context);
      if (varResult != null) return varResult;

      final ctxResult = _contextMacro(name, context);
      if (ctxResult != null) return ctxResult;

      final entry = _registry[name];
      if (entry != null) return entry.fn(args, context);
      return m.group(0)!; // unknown macro → pass through
    });

    result = result.replaceAllMapped(_timeUtcPattern, (m) {
      final offset = int.tryParse(m.group(1)!) ?? 0;
      return DateFormat('HH:mm').format(DateTime.now().toUtc().add(Duration(hours: offset)));
    });
    result = result.replaceAll(_trimPattern, '');

    result = result.replaceAll('\x00', '{{');

    return result;
  }

  String? _varMacro(String name, List<String> args, MacroContext ctx) {
    final isGlobal =
        name.startsWith('setglobal') ||
        name.startsWith('getglobal') ||
        name.startsWith('addglobal') ||
        name.startsWith('incglobal') ||
        name.startsWith('decglobal');
    final op = isGlobal ? name.replaceFirst('global', '') : name;
    if (!{'setvar', 'getvar', 'addvar', 'incvar', 'decvar'}.contains(op)) {
      return null;
    }

    final get = isGlobal ? ctx.getGlobalVar : ctx.getLocalVar;
    final set = isGlobal ? ctx.setGlobalVar : ctx.setLocalVar;
    if (get == null || set == null || args.isEmpty) return null;

    String key = args[0];
    String value = args.length > 1 ? args.sublist(1).join('::') : '';
    if (args.length == 1 && key.contains(':') && op != 'getvar' && op != 'incvar' && op != 'decvar') {
      final i = key.indexOf(':');
      value = key.substring(i + 1);
      key = key.substring(0, i);
    }
    key = key.trim();
    if (key.isEmpty) return null;

    switch (op) {
      case 'setvar':
        set(key, value);
        return '';
      case 'getvar':
        return get(key) ?? '';
      case 'addvar':
        final current = get(key) ?? '';
        final a = num.tryParse(current);
        final b = num.tryParse(value);
        set(key, a != null && b != null ? _numStr(a + b) : '$current$value');
        return '';
      case 'incvar':
      case 'decvar':
        final current = num.tryParse(get(key) ?? '') ?? 0;
        final next = op == 'incvar' ? current + 1 : current - 1;
        set(key, _numStr(next));
        return _numStr(next);
    }
    return null;
  }

  static String _numStr(num n) => n == n.truncate() ? n.truncate().toString() : n.toString();

  String? _contextMacro(String name, MacroContext ctx) {
    switch (name) {
      case 'description':
        return ctx.description;
      case 'personality':
        return ctx.personality;
      case 'scenario':
        return ctx.scenario;
      case 'persona':
        return ctx.userPersona;
      case 'lastmessage':
        return ctx.lastMessage;
      case 'lastusermessage':
        return ctx.lastUserMessage;
      case 'lastcharmessage':
        return ctx.lastCharMessage;
      case 'idle_duration':
      case 'idleduration':
        final d = ctx.idleDuration;
        return d == null ? null : _humanizeDuration(d);
      case 'group':
      case 'groupnotmuted':
        return ctx.groupMemberNames?.join(', ') ?? ctx.characterName;
      case 'charifnotgroup':
        if (ctx.groupMemberNames != null) return '';
        return ctx.characterName;
      case 'notchar':
        final members = ctx.groupMemberNames;
        if (members == null) return null;
        return members.where((n) => n != ctx.characterName).join(', ');
    }
    return null;
  }

  static String _humanizeDuration(Duration d) {
    if (d.inMinutes < 1) return 'less than a minute';
    if (d.inMinutes < 60) {
      return '${d.inMinutes} minute${d.inMinutes == 1 ? '' : 's'}';
    }
    if (d.inHours < 24) return '${d.inHours} hour${d.inHours == 1 ? '' : 's'}';
    return '${d.inDays} day${d.inDays == 1 ? '' : 's'}';
  }

  static String _momentToIcu(String fmt) {
    return fmt
        .replaceAll('YYYY', 'yyyy')
        .replaceAll('YY', 'yy')
        .replaceAll('dddd', 'EEEE')
        .replaceAll('ddd', 'EEE')
        .replaceAll('DD', 'dd')
        .replaceAll('D', 'd')
        .replaceAll('A', 'a');
  }

  static List<String> _splitArgs(String name, String? sep, String? argsStr) {
    if (argsStr == null) return const [];
    if (sep == '::') return argsStr.split('::');
    if (name == 'random' || name == 'pick') {
      return argsStr.split(_unescapedComma).map((s) => s.trim().replaceAll(r'\,', ',')).where((s) => s.isNotEmpty).toList();
    }
    return [argsStr];
  }
}
