// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refractory on the story clock (docs/design/needs-on-the-clock.md,
// "Refractory on the clock"). It counts story minutes: the judge's turns at
// 15 minutes each, worn down by every clock advance, or a quarter hour per
// reply while Passage of Time is off. Pure; NsfwService and ChatService
// apply it.

const int kRefractoryMinutesPerTurn = 15;

const int kTendernessWindowMinutes = 15;

const int kPeakHourMinutes = 60;

const int kPeakFloor = 50;
const int kPeakCap = 3;

int softPeakCost(int arousal, int peaks) {
  final above = arousal > kPeakFloor ? arousal - kPeakFloor : 0;
  return (0.2 * above * peaks.clamp(1, kPeakCap)).round();
}

const int kWarmthTailFloorMinutes = 15;
const int kWarmthTailCapMinutes = 120;

int warmthTailMinutes(int wouldBeLockMinutes, {required bool soft}) {
  if (wouldBeLockMinutes <= 0 && !soft) return 0;
  return (wouldBeLockMinutes ~/ 2).clamp(kWarmthTailFloorMinutes, kWarmthTailCapMinutes);
}

abstract final class RefractoryKeys {
  static const minutes = 'refractoryMinutesRemaining';
  static const total = 'refractoryMinutesTotal';
  static const opened = 'refractoryOpened';
  static const soft = 'refractorySoft';

  static const peaks = 'refractoryPeakMinutes';

  static const tail = 'refractoryTail';
  static const legacyTurns = 'cooldownTurnsRemaining';
  static const legacyTotal = 'cooldownTurnsTotal';
  static const all = [minutes, total, opened, soft, peaks, tail, legacyTurns, legacyTotal];
}

class Refractory {
  const Refractory({
    this.minutes = 0,
    this.total = 0,
    this.opened = false,
    this.soft = false,
    this.peaks = const [],
    this.tail,
  });

  static const none = Refractory();

  final int minutes;
  final int total;
  final bool opened;

  final bool soft;

  final List<int> peaks;

  final Refractory? tail;

  bool get running => minutes > 0;

  bool get tailRunning => (tail?.minutes ?? 0) > 0;

  int get peaksLastHour => peaks.length;

  bool get isOpeningTurn => running && !opened;

  factory Refractory.fromMinutes(int minutes, {bool soft = false, int tailMinutes = 0}) => minutes > 0
      ? Refractory(
          minutes: minutes,
          total: minutes,
          soft: soft,
          tail: tailMinutes > 0 ? Refractory(minutes: tailMinutes, total: tailMinutes) : null,
        )
      : none;

  factory Refractory.tenderness(List<int> peaks, {int tailMinutes = 0, Refractory? keepTail}) => Refractory(
    minutes: kTendernessWindowMinutes,
    total: kTendernessWindowMinutes,
    soft: true,
    peaks: peaks,
    tail: keepTail ?? (tailMinutes > 0 ? Refractory(minutes: tailMinutes, total: tailMinutes) : null),
  );

  factory Refractory.fromJudgeTurns(int turns, {int tailMinutes = 0}) =>
      Refractory.fromMinutes(turns * kRefractoryMinutesPerTurn, tailMinutes: tailMinutes);

  factory Refractory.fromLegacyTurns(int remaining, int total) {
    if (remaining <= 0) return none;
    final t = total > remaining ? total : remaining;
    return Refractory(
      minutes: remaining * kRefractoryMinutesPerTurn,
      total: t * kRefractoryMinutesPerTurn,
      opened: remaining < t,
    );
  }

  static Refractory? read(Map<dynamic, dynamic> src) {
    final tailSrc = src[RefractoryKeys.tail];
    final inner = tailSrc is Map ? Refractory.read(tailSrc) : null;
    final tail = inner != null && inner.running ? inner : null;
    final m = src[RefractoryKeys.minutes];
    if (m is num) {
      final minutes = m.toInt();
      final soft = src[RefractoryKeys.soft] == true;
      final peaks = readPeakStamps(src[RefractoryKeys.peaks]);
      if (minutes <= 0) {
        if (!soft && peaks.isEmpty && tail == null) return none;
        return Refractory(soft: soft, peaks: peaks, tail: tail);
      }
      final t = src[RefractoryKeys.total];
      final total = t is num ? t.toInt() : 0;
      return Refractory(
        minutes: minutes,
        total: total > minutes ? total : minutes,
        opened: src[RefractoryKeys.opened] == true,
        soft: soft,
        peaks: peaks,
        tail: tail,
      );
    }
    final turns = src[RefractoryKeys.legacyTurns];
    if (turns is! num) return null;
    final total = src[RefractoryKeys.legacyTotal];
    final legacy = Refractory.fromLegacyTurns(turns.toInt(), total is num ? total.toInt() : 0);
    if (tail == null) return legacy;
    return Refractory(minutes: legacy.minutes, total: legacy.total, opened: legacy.opened, tail: tail);
  }

  static List<int> readPeakStamps(Object? raw) {
    if (raw is! Iterable) return const [];
    final stamps = raw
        .whereType<num>()
        .map((e) => e.toInt())
        .where((m) => m >= 0 && m < kPeakHourMinutes)
        .toList(growable: false);
    return stamps.length <= kPeakCap ? stamps : stamps.sublist(stamps.length - kPeakCap);
  }

  Map<String, Object> toSnapshot() => {
    RefractoryKeys.minutes: minutes,
    RefractoryKeys.total: total,
    RefractoryKeys.opened: opened,
    if (soft) RefractoryKeys.soft: true,
    if (peaks.isNotEmpty) RefractoryKeys.peaks: peaks,
    if (tail != null) RefractoryKeys.tail: tail!.toSnapshot(),
  };

  ({Refractory refractory, int arousal}) elapse(int elapsed, {required int arousal}) {
    if (elapsed <= 0) return (refractory: this, arousal: arousal);
    final aged = peaks.map((m) => m + elapsed).where((m) => m < kPeakHourMinutes).toList(growable: false);
    if (!running) {
      if (peaks.isEmpty) {
        final t = tail;
        if (t == null) return (refractory: this, arousal: arousal);
        final left = t.minutes - elapsed;
        return (
          refractory: Refractory(
            soft: soft,
            tail: left > 0 ? Refractory(minutes: left, total: t.total) : null,
          ),
          arousal: arousal,
        );
      }
      return (refractory: Refractory(soft: soft, peaks: aged, tail: tail), arousal: arousal);
    }
    final left = minutes - elapsed;
    if (left > 0) {
      return (
        refractory: Refractory(minutes: left, total: total, opened: opened, soft: soft, peaks: aged, tail: tail),
        arousal: arousal,
      );
    }
    if (soft) {
      return (refractory: Refractory(soft: true, peaks: aged, tail: tail), arousal: arousal);
    }
    final empties = aged.isEmpty && tail == null;
    return (
      refractory: empties ? none : Refractory(peaks: aged, tail: tail),
      arousal: arousal < 0 ? arousal ~/ 2 : arousal,
    );
  }

  Refractory markOpened() => isOpeningTurn
      ? Refractory(minutes: minutes, total: total, opened: true, soft: soft, peaks: peaks, tail: tail)
      : this;

  @override
  bool operator ==(Object other) =>
      other is Refractory &&
      other.minutes == minutes &&
      other.total == total &&
      other.opened == opened &&
      other.soft == soft &&
      other.peaks.length == peaks.length &&
      other.peaks.asMap().entries.every((e) => e.value == peaks[e.key]) &&
      other.tail == tail;

  @override
  int get hashCode => Object.hash(minutes, total, opened, soft, Object.hashAll(peaks), tail);

  @override
  String toString() =>
      'Refractory($minutes/$total, opened: $opened, soft: $soft, '
      'peaks: $peaks${tail == null ? '' : ', tail: $tail'})';
}

({String chip, String prompt}) describeRefractory(
  int minutes, {
  required bool clockRunning,
  bool soft = false,
  int peaks = 0,
}) {
  if (minutes <= 0) return (chip: '', prompt: '');
  final String left;
  if (clockRunning) {
    final rounded = ((minutes + 2) ~/ 5) * 5;
    left = 'about ${rounded < 5 ? 5 : rounded} min';
  } else {
    final replies = (minutes + kRefractoryMinutesPerTurn - 1) ~/ kRefractoryMinutesPerTurn;
    left = replies == 1 ? '1 reply' : '$replies replies';
  }
  return soft
      ? (chip: 'Tender for $left · peak ${peaks < 1 ? 1 : peaks}', prompt: '($left left)')
      : (chip: 'Refractory: $left', prompt: '($left left)');
}

const String kRefractoryPreBeat = 'refractory_pre_beat';
const String kRefractoryPostBeat = 'refractory_post_beat';

typedef RefractoryBody = ({Refractory refractory, int arousal});

void noteRefractoryBeat(
  Map<String, dynamic> meta,
  String id, {
  required RefractoryBody before,
  required RefractoryBody after,
}) {
  final pre = Map<String, dynamic>.from(meta[kRefractoryPreBeat] as Map? ?? const {});
  pre.putIfAbsent(id, () => _bodyJson(before));
  meta[kRefractoryPreBeat] = pre;
  final post = Map<String, dynamic>.from(meta[kRefractoryPostBeat] as Map? ?? const {});
  post[id] = _bodyJson(after);
  meta[kRefractoryPostBeat] = post;
}

Map<String, RefractoryBody> refractoryReceipt(Object? raw) {
  if (raw is! Map) return const {};
  final out = <String, RefractoryBody>{};
  for (final entry in raw.entries) {
    final body = entry.value;
    if (body is! Map) continue;
    final arousal = body['arousal'];
    out[entry.key.toString()] = (
      refractory: Refractory.read(body) ?? Refractory.none,
      arousal: arousal is num ? arousal.toInt() : 0,
    );
  }
  return out;
}

Map<String, Object> _bodyJson(RefractoryBody body) => {...body.refractory.toSnapshot(), 'arousal': body.arousal};
