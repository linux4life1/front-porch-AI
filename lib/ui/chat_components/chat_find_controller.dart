// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class FindHighlightScope extends InheritedNotifier<Listenable> {
  FindHighlightScope({super.key, required this.controller, required super.child})
    : super(notifier: controller.highlights);

  final ChatFindController controller;

  static ChatFindController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FindHighlightScope>()?.controller;
}

class FindLeafSplit {
  final FindLeafState? state;
  final Color honey;
  final bool senderRegion;

  const FindLeafSplit(this.state, this.honey, {this.senderRegion = false});

  List<TextSpan> expand(String text, TextStyle? base, {int offset = 0}) {
    final st = state;
    if (st == null) return [TextSpan(text: text, style: base)];
    final ranges = senderRegion ? st.sender : st.body;
    final activeStart = senderRegion ? st.activeSenderStart : st.activeBodyStart;
    final end = offset + text.length;
    final out = <TextSpan>[];
    var pos = 0;
    for (final r in ranges) {
      if (r.end <= offset || r.start >= end) continue;
      final from = (r.start - offset).clamp(0, text.length);
      final to = (r.end - offset).clamp(0, text.length);
      if (from > pos) {
        out.add(TextSpan(text: text.substring(pos, from), style: base));
      }
      out.add(
        TextSpan(
          text: text.substring(from, to),
          style: r.start == activeStart
              ? (base ?? const TextStyle()).copyWith(
                  backgroundColor: honey,
                  color: AppColors.inkOn(honey),
                  fontWeight: FontWeight.w600,
                )
              : (base ?? const TextStyle()).copyWith(backgroundColor: honey.withValues(alpha: 0.25)),
        ),
      );
      pos = to;
    }
    if (out.isEmpty) return [TextSpan(text: text, style: base)];
    if (pos < text.length) {
      out.add(TextSpan(text: text.substring(pos), style: base));
    }
    return out;
  }
}

class FindLeafState {
  final List<({int start, int end})> body;
  final List<({int start, int end})> sender;
  final int? activeBodyStart;
  final int? activeSenderStart;
  const FindLeafState({this.body = const [], this.sender = const [], this.activeBodyStart, this.activeSenderStart});

  static Map<int, FindLeafState> byMessage(List<ChatFindMatch> matches, ChatFindMatch? active) {
    final body = <int, List<({int start, int end})>>{};
    final sender = <int, List<({int start, int end})>>{};
    for (final hit in matches) {
      final into = hit.region == findRegionSender ? sender : body;
      into.putIfAbsent(hit.messageIndex, () => []).add((start: hit.startInRegion, end: hit.endInRegion));
    }
    return {
      for (final i in {...body.keys, ...sender.keys})
        i: FindLeafState(
          body: body[i] ?? const [],
          sender: sender[i] ?? const [],
          activeBodyStart: active?.messageIndex == i && active?.region == findRegionBody ? active!.startInRegion : null,
          activeSenderStart: active?.messageIndex == i && active?.region == findRegionSender
              ? active!.startInRegion
              : null,
        ),
    };
  }
}

class ChatFindController extends ChangeNotifier {
  ChatFindController();

  final ValueNotifier<int> highlights = ValueNotifier<int>(0);
  bool _disposed = false;

  final TextEditingController text = TextEditingController();

  late final FocusNode focus = FocusNode(
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        close();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) {
        step(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );

  ChatService? _service;
  void Function(int messageIndex)? onNavigate;

  bool open = false;
  bool regexOn = false;
  bool caseSensitive = false;

  bool waiting = false;
  int loadedCount = 0;
  int totalCount = 0;

  ChatQuerySpec _spec = compileChatQuery('');
  List<ChatFindMatch> matches = const [];
  int active = -1;

  int _scanSeq = 0;
  String? _scanSessionId;
  Timer? _debounce;
  Timer? _poll;
  Map<ChatMessage, FindLeafState> _leafMap = Map<ChatMessage, FindLeafState>.identity();

  bool get badPattern => _spec.bad || _scanFailed;
  bool _scanFailed = false;

  bool tooSlow = false;
  bool get hasQuery => !_spec.isEmpty && !_spec.bad;
  String get counterLabel {
    if (matches.isEmpty) return 'No matches';
    final total = matches.length >= kFindMatchCap ? '999+' : '${matches.length}';
    return '${active + 1} / $total';
  }

  void attach(ChatService service) {
    _service = service;
    service.addListener(_onTranscriptChanged);
  }

  void _changed({bool repaintBubbles = false}) {
    if (_disposed) return;
    if (repaintBubbles) highlights.value++;
    notifyListeners();
  }

  void openFind() {
    final wasOpen = open;
    open = true;
    _changed(repaintBubbles: !wasOpen);
    focus.requestFocus();
    text.selection = TextSelection(baseOffset: 0, extentOffset: text.text.length);
    if (text.text.trim().isNotEmpty) _runScan();
  }

  void close() {
    open = false;
    waiting = false;
    tooSlow = false;
    _debounce?.cancel();
    _poll?.cancel();
    matches = const [];
    active = -1;
    _leafMap = Map<ChatMessage, FindLeafState>.identity();
    _changed(repaintBubbles: true);
  }

  void scheduleScan() => _debounceScan(fresh: true);

  void _debounceScan({required bool fresh}) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () => _runScan(fresh: fresh));
  }

  void toggleRegex() {
    regexOn = !regexOn;
    _runScan();
  }

  void toggleCase() {
    caseSensitive = !caseSensitive;
    _runScan();
  }

  void step(int direction) {
    if (matches.isEmpty) return;
    active = (active + direction + matches.length) % matches.length;
    final service = _service;
    if (service != null) _rebuildLeafMap(service.messages);
    onNavigate?.call(matches[active].messageIndex);
    _changed(repaintBubbles: true);
  }

  void _onTranscriptChanged() {
    if (!open) return;
    final service = _service;
    if (service == null) return;
    if (_scanSessionId != null && service.currentSessionId != _scanSessionId) {
      close();
      return;
    }
    _debounceScan(fresh: false);
  }

  Future<void> _runScan({bool fresh = true}) async {
    final service = _service;
    if (service == null || !open) return;
    final seq = ++_scanSeq;
    _scanSessionId = service.currentSessionId;
    _spec = compileChatQuery(text.text, regexMode: regexOn, caseSensitive: caseSensitive);
    tooSlow = false;
    _scanFailed = false;
    if (_spec.bad) {
      matches = const [];
      active = -1;
      _leafMap = Map<ChatMessage, FindLeafState>.identity();
      _changed(repaintBubbles: true);
      return;
    }
    waiting = service.isBackfillingHistory;
    if (waiting) _startPolling(service);
    _changed();
    final outcome = await service.findInTranscript(text.text, regexMode: regexOn, caseSensitive: caseSensitive);
    if (seq != _scanSeq || !open) return;
    if (outcome.stale) {
      unawaited(_runScan(fresh: fresh));
      return;
    }
    _poll?.cancel();
    waiting = false;
    tooSlow = outcome.tooSlow;
    _scanFailed = outcome.badPattern;
    matches = outcome.matches;
    active = matches.isEmpty
        ? -1
        : fresh
        ? 0
        : active.clamp(0, matches.length - 1);
    _rebuildLeafMap(service.messages);
    if (fresh && active >= 0) onNavigate?.call(matches[active].messageIndex);
    _changed(repaintBubbles: true);
  }

  void _startPolling(ChatService service) {
    totalCount = 0;
    loadedCount = service.messages.length;
    _poll?.cancel();
    unawaited(
      service.countAllMessages().then((n) {
        if (open && waiting) totalCount = n;
      }),
    );
    _poll = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      if (!open || !waiting) {
        timer.cancel();
        return;
      }
      loadedCount = service.messages.length;
      _changed();
    });
  }

  FindLeafState? leafStateFor(ChatMessage message) => open && hasQuery ? _leafMap[message] : null;

  ChatFindMatch? get activeHit => active >= 0 && active < matches.length ? matches[active] : null;

  void _rebuildLeafMap(List<ChatMessage> messages) {
    final next = Map<ChatMessage, FindLeafState>.identity();
    FindLeafState.byMessage(matches, activeHit).forEach((index, state) {
      if (index < messages.length) next[messages[index]] = state;
    });
    _leafMap = next;
  }

  @override
  void dispose() {
    _disposed = true;
    highlights.dispose();
    _debounce?.cancel();
    _poll?.cancel();
    _service?.removeListener(_onTranscriptChanged);
    text.dispose();
    focus.dispose();
    super.dispose();
  }
}
