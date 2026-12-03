// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Progress lines for the wizard: what it is doing right now, in plain words
// with a bit of cheek, so a twenty-minute run reads as work and not as a
// spinner that says "scouting". One source for the desktop and the phone
// (the relay forwards these lines as they come).

String worldProgressRummaging() => 'Rummaging through the wiki…';

String worldProgressCatalog(int pages, {required bool ranked}) => ranked
    ? 'Found the $pages pages this wiki links to most. Picking the ones '
          'that matter…'
    : 'Found $pages pages. Picking the ones that matter…';

String worldProgressScoutPart(int index, int total, int titles) =>
    'Picking the ones that matter (part $index of $total, $titles pages)…';

String worldProgressScoutPartsOut(int parts, int pages) =>
    'Picking the ones that matter: $parts parts of about $pages pages, '
    'asked together…';

String worldProgressScoutPartDone(int index, int total, int cards, int places) =>
    'Part $index of $total answered: $cards cards'
    '${places > 0 ? ', $places places' : ''}.';

String worldProgressShelfReady(int cards, int places) =>
    'Shelf ready: $cards cards, $places places. Sign the ones to write.';

String worldProgressStagePassed(String stage) => '$stage — passed.';

String worldProgressFillDone(String what, int added) =>
    added == 0 ? 'Nothing new for $what.' : '$what: +$added card${added == 1 ? '' : 's'}.';

String worldProgressReviewed(int passed, int back, String why) =>
    back == 0 ? 'All $passed ${_entries(passed)} passed.' : '$passed passed, $back sent back: ${_clip(why, 110)}';

String worldProgressBookDone(String book, int cards) => '$book\'s book is done: $cards card${cards == 1 ? '' : 's'}.';

String worldProgressWeatherDone(String name) => 'Weather written: $name.';

String worldProgressHalving(int a, int b) =>
    'That was too much at once. Asking again as two halves '
    '($a and $b pages)…';

String worldProgressProseRead() =>
    'The model told it in prose instead of calling the tool. Reading the '
    'answer out of the prose…';

String worldProgressAskingAgain() =>
    'The model told a story instead of answering. Asking again with its '
    'thinking off…';

String worldProgressTimeout(Duration d) => 'No answer in ${worldProgressMinutes(d)}. Hanging up and asking again…';

String worldProgressStumble(Object e) => 'The server stumbled (${_clip('$e', 90)}). Asking again…';

String worldProgressReviewerReading(String stage) => '$stage — the reviewer is reading it…';

String worldProgressRevising(String stage, List<String> feedback, int attempt, int of) {
  final why = feedback.isEmpty ? '' : ': ${_clip(feedback.first, 110)}';
  return 'Sent back$why. Revising (try $attempt of $of)…';
}

String worldProgressFill(String what, int round, int rounds, int candidates) =>
    'Hunting for what the shelf forgot: $what (round $round of $rounds, '
    '$candidates candidates)…';

String worldProgressReading(int pages) => 'Reading up on $pages pages…';

String worldProgressWriting(int from, int to, int of, {String book = ''}) {
  final span = from == to ? 'card $to' : 'cards $from–$to';
  return book.isEmpty ? 'Writing $span of $of…' : 'Writing the $book book: $span of $of…';
}

String worldProgressEntriesReview(int n, {required int attempt, required int of}) => attempt == 1
    ? 'Reading $n fresh ${_entries(n)} against the story…'
    : 'Re-reading $n rewritten ${_entries(n)} (try $attempt of $of)…';

String worldProgressThin(int n, String firstProblem) =>
    '$n ${_entries(n)} came back thin ($firstProblem). Sending '
    '${n == 1 ? 'it' : 'them'} back…';

String worldProgressRewrite(int n, int attempt, int of) =>
    'Rewriting $n ${_entries(n)} the reviewer sent back '
    '(try $attempt of $of)…';

String worldProgressProfile(String name) => 'Walking around $name…';

String worldProgressTriage() => 'Reading your note against the shelf…';

String worldProgressDirected(int n) => 'Rewriting $n ${_entries(n)} the way you asked…';

String worldProgressAdding(String name) => 'Writing $name from its page…';

String worldProgressClimate() => 'Checking the weather…';

String worldProgressMinutes(Duration d) {
  final m = d.inMinutes;
  if (m >= 1) return '$m minute${m == 1 ? '' : 's'}';
  return '${d.inSeconds} seconds';
}

String worldElapsedLabel(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String _entries(int n) => n == 1 ? 'entry' : 'entries';

String _clip(String s, int max) {
  final one = s.replaceAll('\n', ' ').trim();
  return one.length > max ? '${one.substring(0, max)}…' : one;
}

String worldProgressNoWeather() => 'No weather in the record; climate left off.';

String worldProgressSkimPart(int index, int total, int from, int to) =>
    'Skimming the chat · part $index of $total · messages $from to $to…';

String worldProgressSkimDone(int index, int total, int named, String first) =>
    'Part $index of $total · $named named thing${named == 1 ? '' : 's'}'
    '${first.isEmpty ? '' : ': ${_clip(first, 90)}'}';

String worldProgressSkimWeather(String words) => 'Weather in this stretch: ${_clip(words, 80)}';

String worldProgressCardRead(int sections, int entries) =>
    "Reading the character's card · $sections section"
    '${sections == 1 ? '' : 's'}'
    '${entries == 0 ? '' : ' and $entries lore ${_entries(entries)}'} go '
    'straight onto the index';

String worldProgressSkimPlan(int messages, int parts, int objectives) =>
    '$messages messages in $parts part${parts == 1 ? '' : 's'} of 50, each '
    'with its Journal cards and Growth rings'
    '${objectives == 0 ? '' : '; $objectives objective${objectives == 1 ? '' : 's'} join the closing notes'}';

String worldProgressSkimReady(int named) =>
    'Index ready: $named named thing${named == 1 ? '' : 's'}. The scout '
    'reads the index, not the chat.';

const List<String> kWorldCharacterScoutStages = [
  'Skim the chat',
  'Scout the index',
  'Reviewer reads the shelf',
  'Fill what it forgot',
];

int worldCharacterScoutStageOf(String line) {
  final l = line.toLowerCase();
  if (l.startsWith('skimming') ||
      l.startsWith('part ') ||
      l.startsWith('weather in this stretch') ||
      l.startsWith('reading the character') ||
      l.contains('messages in ') ||
      l.startsWith('index ready')) {
    return 0;
  }
  return worldScoutStageOf(line) + 1;
}

const List<String> kWorldScoutStages = ['Scout the index', 'Reviewer reads the shelf', 'Fill what it forgot'];

const List<String> kWorldWriteStages = ['Write the cards', 'Reviewer reads them', 'Places and weather'];

int worldScoutStageOf(String line) {
  final l = line.toLowerCase();
  if (l.startsWith('hunting') || l.startsWith('nothing new') || l.contains(': +') || l.startsWith('shelf ready')) {
    return 2;
  }
  if (l.startsWith('reading the shelf') ||
      l.startsWith('sent back') ||
      l.contains('reviewer is reading') ||
      l.contains('— passed')) {
    return 1;
  }
  return 0;
}

int worldWriteStageOf(String line) {
  final l = line.toLowerCase();
  if (l.startsWith('walking around') ||
      l.startsWith('checking the weather') ||
      l.startsWith('weather written') ||
      l.contains('book is done')) {
    return 2;
  }
  if (l.startsWith('reading ') ||
      l.startsWith('re-reading') ||
      l.startsWith('rewriting') ||
      l.contains('sent back') ||
      l.contains('passed')) {
    return 1;
  }
  return 0;
}

String worldWikiKindGuess(String url) {
  final u = url.toLowerCase();
  if (u.contains('fandom.com') || u.contains('wikipedia.org') || u.contains('/wiki/') || u.contains('wiki.')) {
    return 'MediaWiki';
  }
  if (u.contains('tiddly') || u.contains('github.io')) return 'Tiddly';
  return 'Wiki';
}
