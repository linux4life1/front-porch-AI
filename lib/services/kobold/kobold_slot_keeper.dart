// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The slot keeper. KoboldCpp holds one chat's cache at a time, and every
// short helper prompt (a judge, a journal pass) throws it away, so the next
// reply reads the whole chat again. The keeper saves a chat's cache in one
// of KoboldCpp's memory slots when a reply ends and loads it back before the
// chat's next reply, so a helper in between costs nothing.
//
// It keeps the chat the user has open, always: every reply is saved and
// loaded back, and nothing weighs whether that is worth it. It keeps as many
// of the chats used before it as Settings asks for (none by default) as far
// as memory has room. A chat left behind beyond those is let go, and once
// none is kept the slots are emptied so their memory goes back to the
// system.
//
// It acts only inside the request queue, one request at a time, and steps
// aside at the first sign that its picture of the engine is wrong: leaving
// the cache alone is always safe and only costs speed.

import 'dart:async';
import 'dart:math' as math;

import 'kobold_keeper_budget.dart';
import 'kobold_slot_api.dart';

typedef KoboldUnderSwapLock = Future<T> Function<T>(Future<T> Function() work);

enum _Mode { undecided, off, unprobed, on, aside }

typedef _CacheIdentity = ({String session, String? actor});

class _Saved {
  _Saved(this.slot, this.tokens, this.used);
  final int slot;
  int tokens;
  int used;
}

class KoboldSlotKeeper {
  KoboldSlotKeeper({
    required this._api,
    required this._loadGeneration,
    required this._plan,
    required this._underSwapLock,
    required this._log,
    this._onFailure,
    this._recent,
  });

  final KoboldSlotApi _api;
  final int Function() _loadGeneration;
  final Future<KoboldKeeperPlan> Function() _plan;
  final KoboldUnderSwapLock _underSwapLock;
  final void Function(String) _log;

  final int Function()? _recent;

  final void Function(String why)? _onFailure;

  int? _generation;
  _Mode _mode = _Mode.undecided;

  int _room = 0;
  final Map<_CacheIdentity, _Saved> _saved = {};

  String? _open;
  int _activeWanted = 1;

  bool _settling = false;

  final Set<String> _deleted = {};

  final Set<int> _written = {};

  _CacheIdentity? _live;
  int _outside = 0;
  int _clock = 0;

  int get chats => _mode == _Mode.on || _mode == _Mode.unprobed ? _count : 0;

  int get kept => _saved.length;

  // Opt-in live benchmark events. No chat IDs, names or prompt text.
  void _trace(String event) {
    assert(() {
      if (const bool.fromEnvironment('POV_TRACE')) _log('POV_SLOT $event');
      return true;
    }());
  }

  int? get capacity => _mode == _Mode.on && _generation == _loadGeneration()
      ? math.max(1, _room)
      : null;

  int get _recentWanted => _recent?.call() ?? _room;
  int get _activeCount => math.min(math.max(1, _room), _activeWanted);
  int get _count => koboldKeeperChats(recent: _recentWanted + _activeCount - 1, room: _room);

  Future<void> chatStart(String session, {String? actor, int actorCount = 1}) {
    _open = session;
    _activeWanted = math.max(1, actorCount);
    return _chatStart((session: session, actor: actor));
  }

  Future<void> _chatStart(_CacheIdentity key) => _guarded(() async {
    if (!await _ready()) return;
    if (_live == key) {
      _trace('live');
      return;
    }
    final saved = _saved[key];
    if (saved == null) {
      _trace('miss');
      return;
    }
    final loaded = await _call(_generation!, () => _api.load(saved.slot));
    if (loaded == null) return;
    if (!loaded.ok) {
      _saved.remove(key);
      return;
    }
    if ((loaded.tokens - saved.tokens).abs() > 2) {
      return _stepAside(
        'A saved chat did not come back as it was saved, so something else '
        'is using the saved chats.',
        failure: true,
      );
    }
    _trace('restored slot=${saved.slot} tokens=${loaded.tokens}');
    saved.used = ++_clock;
    _live = key;
  });

  void helperStart() => _live = null;

  Future<void> chatEnd(String session, {String? actor, required bool ok}) {
    final key = (session: session, actor: actor);
    _live = null;
    if (!ok) return Future<void>.value();
    return _guarded(() async {
      if (!await _ready()) return;
      if (_deleted.contains(key.session)) return;
      final generation = _generation!;
      final slot = _slotFor(key);
      if (slot == null) return;
      final KoboldSlotSave? saved;
      try {
        saved = await _call(generation, () => _api.save(slot));
      } on KoboldSlotException catch (e) {
        if (!e.timedOut) rethrow;
        return _stepAside('KoboldCpp did not finish saving a chat in time.');
      }
      if (saved == null) return;
      if (!saved.ok) {
        if (saved.tokens > 0) {
          await _giveBackMemory(generation);
          _stepAside('KoboldCpp could not save a chat, probably for lack of memory.', failure: true);
        }
        return;
      }
      _trace('saved slot=$slot tokens=${saved.tokens} shared=${actor == null} room=$_room');
      _written.add(slot);
      if (_deleted.contains(key.session)) return;
      (_saved[key] ??= _Saved(slot, saved.tokens, 0))
        ..tokens = saved.tokens
        ..used = ++_clock;
      _live = key;
      _trim();
    });
  }

  bool open(String? key) {
    if (_open != key) _activeWanted = 1;
    _open = key;
    return _settleWanted();
  }

  bool _settleWanted() {
    if (_settling) return false;
    _settling = true;
    return true;
  }

  Future<void> settle() {
    _settling = false;
    return _guarded(() async {
      final generation = _generation;
      if (generation == null || generation != _loadGeneration()) return;
      _trim();
      if (_saved.isNotEmpty || _written.isEmpty) return;
      if (!await _giveBackMemory(generation)) return;
      _written.clear();
      _log('No chat is kept ready now, so the memory it took was given back.');
    });
  }

  void _trim() {
    final current = _saved.entries.where((e) => e.key.session == _open).toList()
      ..sort((a, b) => b.value.used.compareTo(a.value.used));
    final others = _saved.entries.where((e) => e.key.session != _open).toList()
      ..sort((a, b) => b.value.used.compareTo(a.value.used));
    for (final e in current.skip(_activeCount)) {
      _saved.remove(e.key);
    }
    for (final e in others.skip(math.max(0, _count - _activeCount))) {
      _saved.remove(e.key);
    }
  }

  void outsideStart() {
    _outside++;
    _live = null;
  }

  void outsideEnd() {
    if (_outside > 0) _outside--;
    _live = null;
  }

  bool forget(String key) {
    _saved.removeWhere((identity, _) => identity.session == key);
    _deleted.add(key);
    if (_live?.session == key) _live = null;
    return _settleWanted();
  }

  Future<bool> _ready() async {
    final generation = _loadGeneration();
    if (_generation != generation) {
      final plan = await _plan();
      if (plan.undecided || generation != _loadGeneration()) return false;
      _generation = generation;
      _saved.clear();
      _deleted.clear();
      _written.clear();
      _live = null;
      if (plan.keeps) {
        _mode = _Mode.unprobed;
        _room = plan.chats;
        // Debug journeys may simulate less available RAM. Never enlarge
        // the hardware plan or bypass the ownership and model checks.
        assert(() {
          const limit = int.fromEnvironment('POV_SLOT_LIMIT');
          if (limit > 0) _room = math.min(_room, limit);
          return true;
        }());
      } else {
        _mode = _Mode.off;
        _room = 0;
        final why = plan.why;
        if (why != null) _log(why);
      }
    }
    if (_outside > 0) return false;
    return switch (_mode) {
      _Mode.unprobed => await _probe(),
      _Mode.on => true,
      _ => false,
    };
  }

  Future<bool> _probe() async {
    final check = await _call(_generation!, _api.check);
    if (check == null) return false;
    if (!check.ok || check.slotTokens.isEmpty) {
      _stepAside(
        'KoboldCpp does not keep saved chats here (it needs admin mode and a '
        'model loaded).',
      );
      return false;
    }
    if (check.slotTokens.any((t) => t > 0)) {
      _stepAside(
        'KoboldCpp already holds saved chats that are not from this session, '
        'so they are left alone.',
      );
      return false;
    }
    if (check.slotTokens.length < _room) _room = check.slotTokens.length;
    _mode = _Mode.on;
    final count = _count;
    _log(
      count == 1
          ? 'Keeping the open chat ready in memory, so a reply after a check '
                'does not read it all again.'
          : 'Keeping up to $count chats ready in memory, so coming back to '
                'one does not read it all again.',
    );
    return true;
  }

  int? _slotFor(_CacheIdentity key) {
    final count = _count;
    if (key.session != _open && count <= _activeCount) return null;
    final own = _saved[key];
    if (own != null) return own.slot;
    final taken = {for (final s in _saved.values) s.slot};
    for (var slot = 0; slot < count; slot++) {
      if (!taken.contains(slot)) return slot;
    }
    final others = _saved.entries.where((e) => e.key.session != _open).toList();
    // When all physical slots belong to this group, discard its coldest
    // perspective rather than exceeding the hardware plan.
    final candidates = others.isEmpty && key.session == _open
        ? _saved.entries
        : others;
    if (candidates.isEmpty) return null;
    final oldest = candidates.reduce((a, b) => a.value.used <= b.value.used ? a : b);
    _trace('evicted slot=${oldest.value.slot}');
    _saved.remove(oldest.key);
    return oldest.value.slot;
  }

  Future<T?> _call<T>(int generation, Future<T> Function() call) => _underSwapLock<T?>(() async {
    if (_loadGeneration() != generation) return null;
    return call();
  });

  Future<bool> _giveBackMemory(int generation) async {
    try {
      return await _call(generation, _api.clear) ?? false;
    } on KoboldSlotException catch (e) {
      _log('The saved chats could not be cleared: ${e.message}');
      return false;
    }
  }

  Future<void> _guarded(Future<void> Function() body) async {
    try {
      await body();
    } on KoboldSlotException catch (e) {
      if (!e.busy) _stepAside(e.message, failure: _mode == _Mode.on);
    } on Object catch (e) {
      _stepAside('Something unexpected happened ($e).', failure: _mode == _Mode.on);
    }
  }

  void _stepAside(String why, {bool failure = false}) {
    _mode = _Mode.aside;
    _room = 0;
    _live = null;
    _saved.clear();
    _log('Chats are no longer kept ready: $why');
    if (failure) _onFailure?.call(why);
  }
}
