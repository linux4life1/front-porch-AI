// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _layout = 'lib/services/storage/settings/sidebar_layout.dart';
const _stateDart = 'lib/ui/chat_components/sidebar/character_state/character_state_group.dart';
const _bodyDart = 'lib/ui/chat_components/sidebar/sidebar_body.dart';
const _webSidebar = 'web_ui/src/components/ChatSidebar.tsx';

const _desktopOnlySections = {
  'lite_banner':
      'The desktop shows a banner section for a lite guest. The web says the '
      'same thing inside Character State ("Lite NPC — no realism or needs '
      'tracking for this guest."), which is the only place it matters there.',
};
const _webOnlySections = <String, String>{};

const _sectionIdMap = <String, String>{};

const _deadLeafIds = {
  'member_card':
      'Left over from the pre-PR-2 group card. Nothing renders it; it is '
      'never in the visible list, so it resolves to nothing in either mode.',
};

const _groupDiffersLeaves = <String, String>{};

const _oneToOneOnlyLeaves = <String, String>{};

const _webLeafMarkers = {
  'realism_off': 'realism-off',
  'bond_bars': 'label="Short-Term Bond"',
  'fixation': 'stat-fixation',
  'needs': '💗 Needs',
  'boons_bogies': '✨ Boons &amp; Bogies',
  'ambitions': 'state-ambitions',
  'pockets': 'state-pockets',
  'time': 'className="state-time"',
};
const _noWebTwin = <String, String>{};

String _read(String path) => File(path).readAsStringSync();

List<String> _ids(String listBody) =>
    RegExp(r"""['"]([a-z_]+)['"]""").allMatches(listBody).map((m) => m.group(1)!).toList();

String _stripLineComments(String s) => s.split('\n').map((l) => l.replaceFirst(RegExp(r'\s//.*$'), '')).join('\n');

List<String> _dartList(String source, String pattern) {
  final m = RegExp(pattern, dotAll: true).firstMatch(_stripLineComments(source));
  if (m == null) fail('Could not find $pattern in the Dart source.');
  return _ids(m.group(1)!);
}

String _webStateCase(String tsx) {
  final start = tsx.indexOf("case 'character_state':");
  final end = tsx.indexOf("case 'journal_memory':");
  if (start < 0 || end < start) {
    fail("web ChatSidebar.tsx lost its case 'character_state' block.");
  }
  return tsx.substring(start, end);
}

List<String> _byOffset(Map<String, int> at) {
  final entries = at.entries.toList()..sort((a, b) => a.value - b.value);
  return [for (final e in entries) e.key];
}

String get _webSrc => Platform.environment['ONE_UI_WEB_ROOT'] ?? 'web_ui/src';

String _w(String rel) {
  final f = File('$_webSrc/$rel');
  return (f.existsSync() ? f.readAsStringSync() : '')
      .replaceAll('&amp;', '&')
      .replaceAll('&apos;', "'")
      .replaceAll('&quot;', '"');
}

String _d(String rel) => File('lib/ui/$rel').readAsStringSync();

String _splice(String text, String marker, String extra) {
  final at = text.indexOf(marker);
  if (at < 0) fail('"$marker" is gone from the source it is spliced into.');
  return text.substring(0, at) + extra + text.substring(at);
}

String _wSplice(String text, String marker, String extra) =>
    text.contains(marker) ? _splice(text, marker, extra) : text;

String _wBetween(String text, String from, [String? to]) => text.contains(from) ? _between(text, from, to) : '';

String _between(String text, String from, [String? to]) {
  final a = text.indexOf(from);
  if (a < 0) fail('"$from" is gone from the source.');
  final b = to == null ? -1 : text.indexOf(to, a + from.length);
  return b < 0 ? text.substring(a) : text.substring(a, b);
}

List<String> _orderProblems(String source, List<String> labels) {
  final problems = <String>[];
  var cursor = 0;
  for (final l in labels) {
    final re = RegExp(r"['\x22>`]\s*" + RegExp.escape(l) + r"(?=['\x22<:`]|\s*\$\{|\s*\{|\s\(|\s·|\s*<|\sChats)");
    final m = re.firstMatch(source.substring(cursor));
    if (m == null) {
      problems.add(re.hasMatch(source) ? '"$l" is out of order' : '"$l" is missing');
      continue;
    }
    cursor += m.end;
  }
  return problems;
}

void _expectLeaves(String surface, String desktop, String web, List<String> l) {
  expect(
    _orderProblems(desktop, l),
    isEmpty,
    reason:
        '$surface: the desktop sources lost or moved a leaf. Fix the list '
        'with the maintainer; never just the web.',
  );
  expect(_orderProblems(web, l), isEmpty, reason: '$surface: the web editor differs from the desktop editor.');
}

String _webFields(String text, String page) => text.replaceAllMapped(RegExp(r"field\('(\w+)'\)"), (m) {
  final f = RegExp("key: '${m.group(1)}', label: '([^']+)'").firstMatch(page);
  return f == null ? m.group(0)! : '>${f.group(1)}<';
});

String _desktopDetails() {
  var identity = _d('widgets/identity_chip_lists.dart');
  for (final (call, file) in [
    ('PlanLinesEditor(', 'widgets/plan_lines_editor.dart'),
    ('WorkRow(', 'widgets/work_row.dart'),
    ('BirthdayRow(', 'widgets/birthday_row.dart'),
    ('WardrobeChipSection(', 'widgets/wardrobe_chip_section.dart'),
  ]) {
    identity = _splice(identity, call, _d(file));
  }
  var tab = _d('pages/edit_character_page/edit_character_details_tab.dart');
  tab = _splice(tab, 'EditorTagsField(', _d('pages/edit_character_page/editor_tags_field.dart'));
  tab = _splice(tab, 'EditCharacterRealismSection(', identity);
  var form = _d('widgets/realism_form_section.dart');
  form = _splice(form, 'RealismTimeDayCard(', _d('widgets/realism_form_section/realism_time_day_card.dart'));
  form = _splice(form, 'StoryBeginsRow(', _d('widgets/story_begins_row.dart'));
  form = _splice(form, 'needsFormSection!', _d('widgets/needs_form_section.dart'));
  form = _splice(form, 'RealismRelationshipCard(', _d('widgets/realism_form_section/realism_relationship_card.dart'));
  form = _splice(
    form,
    'RealismOptionalFeaturesCard(',
    _d('widgets/realism_form_section/realism_optional_features_card.dart'),
  );
  form = _splice(form, 'RecoveryBlock(', _d('widgets/realism_form_section/recovery_block.dart'));
  form = _splice(form, 'memberStartsAwayRow(', _d('widgets/realism_form_section/member_starts_away_row.dart'));
  return tab +
      _d('widgets/realism_form_section/realism_master_toggle.dart') +
      form +
      _d('pages/edit_character_page/group_member_mode.dart');
}

String _webDetails() {
  final page = _w('pages/CharacterEditPage.tsx');
  final realism = _w('components/realism/RealismFormSection.tsx');
  var identity = _wBetween(realism, 'export function IdentitySections');
  for (final name in ['WorkFields', 'BirthdayFields']) {
    identity = _wSplice(identity, '<$name', _wBetween(identity, 'function $name(', '\nfunction '));
  }
  var form = _wBetween(realism, 'export function RealismFormSection', 'export function IdentitySections');
  var needsSrc = _w('components/realism/NeedsFormSection.tsx');
  final bars = RegExp(r"\['(\w+)', 'needsBaseline").allMatches(needsSrc).map((m) => '>${m.group(1)}<').join();
  needsSrc = needsSrc
      .replaceFirst(RegExp(r'const NEEDS.*?\n\];', dotAll: true), '')
      .replaceFirst('{NEEDS.map(', '$bars{NEEDS.map(');
  form = _wSplice(form, '{needs}', needsSrc);
  form = _wSplice(form, '<RelationshipFields', _w('components/realism/RelationshipFields.tsx'));
  form = _wSplice(form, '<RecoveryBlock', _w('components/realism/RecoveryBlock.tsx'));
  form = _wSplice(
    form,
    '<StoryStartChips',
    _wBetween(_w('components/realism/realismChrome.tsx'), 'function StoryChip('),
  );
  var details = _wBetween(page, "tab === 'Details'", "tab === 'Dialogue'");
  details = details.replaceAllMapped(RegExp(r"field\('(\w+)'\)"), (m) {
    final f = RegExp("key: '${m.group(1)}', label: '([^']+)'").firstMatch(page);
    return f == null ? m.group(0)! : '>${f.group(1)}<';
  });
  details = _wSplice(details, '<TagsField', _w('components/TagsField.tsx'));
  details = _wSplice(details, '<IdentitySections', identity);
  details = _wSplice(details, '<RealismFormSection', form);
  return details;
}

const _detailsLeaves = [
  'Identity',
  'Name',
  'Tags',
  'Voice',
  'Personality & World',
  'Description',
  'Personality',
  'Scenario',
  'Advanced Prompts',
  'System Prompt',
  'Post-History Instructions',
  'Ambitions',
  'Long-term goals',
  'Plan lines',
  'Work',
  'Occupation',
  'What the job is',
  'Start',
  'End',
  'Birthday',
  'Likes & Dislikes',
  'Drawn to',
  'Put off by',
  'Pockets & Wardrobe',
  'Wearing',
  'Carrying',
  'Intimate preferences',
  'Warms to',
  'Not interested in',
  'Enable Realism Engine',
  'Time & Day',
  'Time of Day',
  'Day Number',
  'Story begins',
  'Needs Simulation',
  'Hunger',
  'Bladder',
  'Energy',
  'Social',
  'Fun',
  'Hygiene',
  'Comfort',
  'Enjoys low hygiene',
  'Pace',
  'Relationship',
  'Short-Term Bond',
  'Long-Term Bond',
  'Trust Level',
  'Starting Emotion',
  'Optional Features',
  'Afterglow',
  'Recovery after intimacy',
  'Starts away',
  'Chaos Mode (Chance Time)',
  'Realism Verification (Director/Verifier)',
  'Max reprocess passes',
  'Strictness',
  'Director authority (needs)',
];

const _groupLeaves = [
  'Identity',
  'Group name',
  'Cast',
  'Remove…',
  '+ Add a character',
  'Bring back a removed member',
  'Turns',
  'Turn order',
  'Auto-advance',
  'Start this group in Director Mode',
  'Voice',
  'Personality & World',
  'Personality',
  'Scenario',
  'Advanced Prompts',
  'System Prompt',
  'Post-History Instructions',
  'Per-character, in this group only (optional)',
  'Strength',
  'Tags',
  'Realism Engine',
  'These settings only affect new chats with this group.',
  'Time & Day',
  'Time of Day',
  'Day Number',
  'Story begins',
  'Chaos Mode (Chance Time)',
  'Realism Verification (Director/Verifier)',
  'Max reprocess passes',
  'Strictness',
  'Director authority (needs)',
  'Starting feelings between members',
];

String _desktopGroupDetails() {
  const files = [
    'pages/edit_group/edit_group_cast_cards.dart',
    'pages/edit_group/edit_group_prompt_cards.dart',
    'pages/edit_group/edit_group_realism_card.dart',
  ];
  final all = files.map(_d).join('\n');
  String cls(String name) => _between(all, 'class $name ', '\nclass ');
  var form = '';
  final tab = _d('pages/edit_group/edit_group_details_tab.dart');
  for (final m in RegExp(r'(EditGroup\w+Card)\(').allMatches(tab)) {
    var c = cls(m.group(1)!);
    if (m.group(1) == 'EditGroupRealismCard') {
      c = _splice(c, 'RealismTimeDayCard(', _d('widgets/realism_form_section/realism_time_day_card.dart'));
      c = _splice(c, 'StoryBeginsRow(', _d('widgets/story_begins_row.dart'));
      c = _splice(
        c,
        'RealismVerificationControls(',
        _d('widgets/realism_form_section/realism_optional_features_card.dart'),
      );
    }
    form += c;
  }
  return form;
}

void _leafTests() {
  test('character editor Details: every leaf, in order, desktop and web '
      '(1:1, Realism on)', () {
    _expectLeaves('Details', _desktopDetails(), _webDetails(), _detailsLeaves);
  });

  test('member editor Details: the same leaves, then "In the group"', () {
    final w = _webDetails() + _w('components/GroupMemberSection.tsx');
    _expectLeaves('Member Details', _desktopDetails(), w, [..._detailsLeaves, 'In']);
  });

  test('character editor Dialogue: every leaf, in order', () {
    final d = _d('pages/edit_character_page/edit_character_dialogue_tab.dart');
    final page = _w('pages/CharacterEditPage.tsx');
    final w = _wSplice(
      _webFields(_wBetween(page, "tab === 'Dialogue'", "tab === 'Lorebook'"), page),
      '<AltGreetingsEditor',
      _w('components/AltGreetingsEditor.tsx'),
    );
    _expectLeaves('Dialogue', d, w, [
      'First Message',
      'Opening Message',
      'Alternate Greetings',
      'Add',
      'No alternate greetings yet',
      'Greeting',
      'Remove greeting',
      'Example Dialogue',
      'Example Conversations',
    ]);
  });

  test('character editor Lorebook: header, actions, empty state and every '
      'entry field, in order', () {
    final d =
        _d('pages/edit_character_page/edit_character_lorebook_tab.dart') +
        _d('pages/edit_character_page/edit_character_lore_card.dart') +
        _d('dialogs/lorebook_entry_dialog.dart') +
        _d('dialogs/lorebook_entry/lorebook_entry_advanced.dart');
    final page = _w('pages/CharacterEditPage.tsx');
    final editor = _w('components/LoreEntriesEditor.tsx');
    final w = _wSplice(
      _wBetween(page, "tab === 'Lorebook'", "tab === 'Worlds'"),
      '<LoreEntriesEditor',
      _wSplice(
        _wBetween(editor, 'export function LoreEntriesEditor'),
        '<LoreEntryFields',
        _wBetween(editor, 'export function LoreEntryFields', 'export function LoreEntriesEditor'),
      ),
    );
    _expectLeaves('Lorebook', d, w, [
      'Lorebook',
      'World lore entries inject context when keywords are detected.',
      'Import file',
      'Export file',
      'From character',
      'Add Entry',
      'No lorebook entries yet',
      'Add entries to inject context-aware world lore.',
      'Always Active',
      'Depth',
      'Edit entry',
      'Delete entry',
      'Add Lorebook Entry',
      'Edit Lorebook Entry',
      'Simple',
      'Advanced',
      'Name (optional)',
      'Keywords (comma separated)',
      'Enabled',
      'Always Active',
      'Sticky Depth',
      'Chance to trigger',
      'Placement',
      'Conditions',
      'Secondary keywords (comma separated)',
      'Secondary logic',
      'Keywords are regex patterns',
      'Placement & priority',
      'Position',
      'Depth',
      'Speak as',
      'Order',
      'Ignore token budget',
      'Timing (messages)',
      'Sticky',
      'Cooldown',
      'Delay',
      'Chain reactions',
      'Can be triggered by other lore',
      'Can trigger other lore',
      'Only via chaining, level',
      'Matching overrides',
      'Scan depth',
      'Case sensitive',
      'Whole words',
      'Variety group',
      'Weight',
      'Prioritize in group',
      'Score by matched keys',
    ]);
  });

  test('Edit group Details: every leaf, in order, desktop and web', () {
    final page = _w('pages/GroupEditPage.tsx');
    var web = _wBetween(page, "tab === 'Details'", "tab === 'Dialogue'");
    web = web.replaceAllMapped(RegExp(r"field\('(\w+)'\)"), (m) {
      final f = RegExp("key: '${m.group(1)}', label: '([^']+)'").firstMatch(page);
      return f == null ? m.group(0)! : '>${f.group(1)}<';
    });
    _expectLeaves('Edit group Details', _desktopGroupDetails(), web, _groupLeaves);
  });

  test('the web editor has nothing the desktop editor lacks, and the removed '
      'controls live where the desktop keeps them', () {
    final editor = [_w('pages/CharacterEditPage.tsx'), _w('components/realism/RealismFormSection.tsx')].join();
    for (final gone in ['Auto passage of time', 'Avatars & expressions', 'Delete character', 'AvatarManager']) {
      expect(editor, isNot(contains(gone)), reason: '$gone is not in the desktop editor');
    }
    expect(_d('pages/home/cards/home_card_menu.dart'), contains("'Avatar Gallery'"));
    expect(_d('pages/chat_page.main_settings_items.dart'), contains("'Avatar Gallery'"));
    expect(_w('components/library/cardMenus.ts'), contains("'Avatar Gallery'"));
    expect(_w('components/ChatSidebar.tsx'), contains("'Avatar Gallery'"));
    expect(_w('components/ChatSidebar.tsx'), contains('/library'));
    expect(
      File('lib/services/web/routes/group_routes.dart').readAsStringSync(),
      contains('/api/groups/<id>/members/<memberId>/library'),
    );
    expect(_w('components/AvatarGalleryModal.tsx'), contains('Avatar Gallery'));
    expect(_d('settings/tabs/porch_life_tab.dart'), contains('PorchLifeTimeGroup('));
    expect(_d('settings/tabs/porch_life_groups.dart'), contains("'Passage of Time'"));
    expect(_w('components/PorchLifeSettings.tsx'), contains('label="Passage of Time"'));
    List<String> labels(String src, RegExp re) => [for (final m in re.allMatches(src)) m.group(1)!];
    final dartMenu = _between(
      _d('pages/home/cards/home_card_menu.dart'),
      'characterCardMenuItems',
      'groupCardMenuItems',
    );
    final webMenu = _wBetween(
      _w('components/library/cardMenus.ts'),
      'export function characterCardMenu',
      'export function groupCardMenu',
    );
    expect(
      labels(webMenu, RegExp(r"label: '([^']+)'")),
      labels(dartMenu, RegExp(r"label: '([^']+)'")),
      reason: 'the character card menu differs from the desktop menu',
    );
  });

  test('the group, folder and import menus list the desktop items in order', () {
    List<String> labels(String src, RegExp re) => [for (final m in re.allMatches(src)) m.group(1)!];
    final label = RegExp(r"label: '([^']+)'");
    final menus = _w('components/library/cardMenus.ts');
    final home = _d('pages/home/cards/home_card_menu.dart');
    expect(
      labels(_wBetween(menus, 'export function groupCardMenu', 'export function folderCardMenu'), label),
      labels(_between(home, 'groupCardMenuItems', '\n}\n'), label),
      reason: 'the group card menu differs from the desktop menu',
    );
    expect(
      labels(_wBetween(menus, 'export function folderCardMenu', 'export function importCardMenu'), label),
      labels(_d('pages/home/cards/folder_grid_card.dart'), label),
      reason: 'the folder card menu differs from the desktop menu',
    );
    expect(
      labels(_wBetween(menus, 'export function importCardMenu'), label),
      labels(_d('pages/home/widgets/toolbar/home_toolbar_actions.dart'), RegExp(r"row\(Icons\.\w+, '([^']+)'\)")),
      reason: 'the import menu differs from the desktop menu',
    );
    final bar = _w('components/library/LibraryToolbar.tsx');
    for (final t in ['Multi-select characters (for organizing, moving, etc.)', 'Import or discover characters']) {
      expect(bar, contains('title="$t"'));
    }
    expect(bar, contains("inFolder ? 'New Subfolder' : 'New Folder'"));
  });

  test('the home toolbar, selection bar, nav and Delete Folder match the '
      'desktop', () {
    expect(_d('pages/home/home_actions/home_card_menu_actions.dart'), isNot(contains('not yet implemented')));
    expect(_w('pages/CharactersPage.tsx'), isNot(contains('not yet implemented')));
    expect(_w('hooks/useLibrary.actions.ts'), contains('/duplicate'));
    expect(
      File('lib/services/web/routes/group_routes.dart').readAsStringSync(),
      contains("'/api/groups/<id>/duplicate'"),
    );
    final bar = _w('components/library/LibraryToolbar.tsx');
    final actions = _d('pages/home/widgets/toolbar/home_toolbar_actions.dart');
    final selection = _d('pages/home/widgets/toolbar/home_toolbar_selection.dart');
    final desktopTips = [
      for (final m in RegExp(
        r"tooltip:\s*'([^']+)'",
      ).allMatches(_between(actions, 'homeToolbarActionButtons', 'homeToolbarImportItems')))
        m.group(1)!,
    ];
    final webTips = [for (final m in RegExp(r'title=\{?"([^"]+)"').allMatches(bar)) m.group(1)!];
    final wanted = [
      for (final t in desktopTips)
        if (t != 'New Subfolder') t,
    ];
    expect(_orderProblems(bar, wanted.map((t) => t).toList()), isEmpty);
    expect(webTips, containsAll(wanted.where((t) => t.startsWith('Refresh'))));
    final nav = _w('components/Layout.tsx');
    final side = _d('widgets/sidebar.dart');
    for (final l in ['AI Character Creator', 'Create Character', 'Create Group Chat']) {
      expect(side, contains("'$l'"));
      expect(nav, contains("label: '$l'"));
      expect(bar, isNot(contains(l)));
    }
    for (final l in ['Cancel selection', 'Select all', 'Select none']) {
      expect(selection, contains("'$l'"));
      expect(bar, contains(l));
    }
    final dartDlg = _d('pages/home/home_actions/home_folder_dialogs.dart');
    final webPage = _w('pages/CharactersPage.tsx');
    for (final t in [
      'Delete Folder Only',
      'Delete Folder + Characters…',
      'return to the top level.',
      'groups are kept and return to the top level',
    ]) {
      expect(dartDlg, contains(t));
      expect(webPage, contains(t));
    }
    expect(dartDlg, contains('if (charCount > 0)'));
    expect(webPage, contains('characterCount ?? 1) > 0'));
    expect(_d('pages/home/library_selection.dart'), contains('organize'));
    expect(_w('hooks/useLibrary.ts'), contains('startOrganizing'));
  });

  test('the web nav is the desktop sidebar, plus only Account (web sign-in)', () {
    final side = _between(_d('widgets/sidebar.dart'), 'static const labels = [', '];');
    final dartNav = [for (final m in RegExp(r"'([^']+)'").allMatches(side)) m.group(1)!];
    final nav = _wBetween(_w('components/Layout.tsx'), 'const NAV', '];');
    final webNav = [
      for (final m in RegExp(r"label: '([^']+)'").allMatches(nav))
        if (m.group(1) != 'Account') m.group(1)!,
    ];
    expect(webNav, dartNav, reason: 'the web nav differs from the sidebar');
    for (final gone in ["'Chat'", "'Stories'", "'Remote'", "'Characters'"]) {
      expect(nav, isNot(contains('label: $gone')));
    }
    expect(_w('components/HomeModeToggle.tsx'), allOf(contains("'Chats'"), contains("'Porch Stories'")));
    expect(
      _w('pages/SettingsPage.tsx'),
      isNot(contains('<RemoteAccessPage embedded')),
      reason: 'remote-access/tunnel setup is desktop-only (maintainer 2026-11-13)',
    );
    expect(
      _w('pages/SettingsPage.tsx'),
      contains('data-section="voice-media"'),
      reason: 'the web tab strip keeps Voice & Media (where cleanup moved)',
    );
    expect(_w('App.tsx'), contains('path="/persona"'));
  });

  test('the lore entry editor is a dialog with the desktop controls', () {
    final dart = _d('dialogs/lorebook_entry_dialog.dart');
    final web = _w('components/LoreEntriesEditor.tsx');
    expect(web, contains('data-testid="lore-entry-dialog"'));
    expect(_orderProblems(_wBetween(web, 'export function LoreEntriesEditor'), ['Cancel', 'Add', 'Save']), isEmpty);
    expect(_orderProblems(dart, ['Cancel', 'Add', 'Save']), isEmpty);
    expect(RegExp('Slider\\(').allMatches(dart).length, 2);
    final fields = _wBetween(web, 'export function LoreEntryFields', 'export function LoreEntriesEditor');
    expect(RegExp('type="range"').allMatches(fields).length, 2);
    expect(fields, contains('!entry.constant'));
  });

  test('character editor Worlds: the same section copy', () {
    final d = _d('widgets/group_setting_picker/group_worlds_section.dart');
    final w = _w('components/groupSetting/CharacterWorldsSection.tsx');
    _expectLeaves('Worlds', d, w, [
      'Where new chats meet',
      'New chats',
      'Applies to new chats of this group.',
      'Worlds now have two roles.',
    ]);
  });
}

void main() {
  _leafTests();
  final layout = _read(_layout);
  final stateDart = _read(_stateDart);
  final bodyDart = _read(_bodyDart);
  final web = _read(_webSidebar);

  final desktopSections = _dartList(layout, r'_kSidebarOrderDefault\s*=\s*\[(.*?)\];');
  final desktopLeaves = _dartList(layout, r"'character_state'\s*:\s*\[(.*?)\]");

  test('desktop and web default section order are the same list', () {
    final webSections = _ids(
      RegExp(r'const WIDE_DEFAULTS\s*=\s*\[(.*?)\];', dotAll: true).firstMatch(web)?.group(1) ??
          fail('web ChatSidebar.tsx lost WIDE_DEFAULTS.'),
    );

    final unpartnered = <String>[
      for (final id in desktopSections)
        if (!_desktopOnlySections.containsKey(id) && !webSections.contains(_sectionIdMap[id] ?? id))
          'desktop "$id" has no web section',
      for (final id in webSections)
        if (!_webOnlySections.containsKey(id) && !desktopSections.any((d) => (_sectionIdMap[d] ?? d) == id))
          'web "$id" has no desktop section',
    ];
    expect(unpartnered, isEmpty, reason: unpartnered.join('\n'));

    final desktopShared = [
      for (final id in desktopSections)
        if (!_desktopOnlySections.containsKey(id)) _sectionIdMap[id] ?? id,
    ];
    final webShared = [
      for (final id in webSections)
        if (!_webOnlySections.containsKey(id)) id,
    ];
    expect(
      webShared,
      desktopShared,
      reason:
          'The web ChatSidebar WIDE_DEFAULTS and the desktop '
          '_kSidebarOrderDefault must list the shared sections in the same '
          'order (one UI, however it is used).',
    );
  });

  test('the exemption tables name ids that exist', () {
    expect(
      _desktopOnlySections.keys.every(desktopSections.contains),
      isTrue,
      reason: 'a _desktopOnlySections id is no longer in the desktop list',
    );
    final webSections = RegExp(r'const WIDE_DEFAULTS\s*=\s*\[(.*?)\];', dotAll: true).firstMatch(web)!.group(1)!;
    expect(
      _webOnlySections.keys.every(_ids(webSections).contains),
      isTrue,
      reason: 'a _webOnlySections id is no longer in the web list',
    );
    expect(
      _deadLeafIds.keys.every(desktopLeaves.contains),
      isTrue,
      reason: 'a _deadLeafIds id is no longer in the desktop leaf list',
    );
  });

  test('desktop and web Character State show the same leaves in order', () {
    final webCase = _webStateCase(web);
    final at = <String, int>{};
    for (final e in _webLeafMarkers.entries) {
      final i = webCase.indexOf(e.value);
      if (i < 0) {
        fail('web Character State lost the "${e.key}" leaf (${e.value}).');
      }
      at[e.key] = i;
    }
    final webOrder = _byOffset(at);

    final desktopLive = [
      for (final id in desktopLeaves)
        if (!_deadLeafIds.containsKey(id) && !_noWebTwin.containsKey(id)) id,
    ];
    expect(
      webOrder,
      desktopLive,
      reason:
          'web Character State renders $webOrder; the desktop '
          '_kLeafDefaults[character_state] is $desktopLive. Same leaves, '
          'same order, or add a reasoned exemption.',
    );

    final afterglow = webCase.indexOf('aria-label="Afterglow"');
    expect(afterglow, greaterThan(at['bond_bars']!));
    expect(afterglow, lessThan(at['fixation']!));
  });

  test('a group shows the same Character State leaves as 1:1', () {
    final visible = _dartList(stateDart, r'final visible = <String>\[(.*?)\n    \];');
    final portions = RegExp(
      r"case '([a-z_]+)':",
    ).allMatches(_stripLineComments(stateDart)).map((m) => m.group(1)!).toSet();

    final live = desktopLeaves.where((id) => !_deadLeafIds.containsKey(id));
    expect(visible.toSet(), live.toSet(), reason: 'visible vs defaults');
    expect(portions, live.toSet(), reason: 'rendered portions vs defaults');

    final body = RegExp(
      r'final visible = <String>\[(.*?)\n    \];',
      dotAll: true,
    ).firstMatch(_stripLineComments(stateDart))!.group(1)!;
    final gated = <String>{};
    for (final entry in body.split(RegExp(r",\s*\n\s*(?=if|')"))) {
      final id = _ids(entry.substring(entry.lastIndexOf('if')));
      if (entry.contains('isGroup') && id.isNotEmpty) gated.add(id.last);
    }
    expect(
      gated,
      _groupDiffersLeaves.keys.toSet(),
      reason:
          'A leaf gated on isGroup shows differently in a group than in 1:1; '
          'declare it in _groupDiffersLeaves with a reason, or remove the gate.',
    );
    expect(
      _oneToOneOnlyLeaves.keys.every(live.contains),
      isTrue,
      reason: 'a _oneToOneOnlyLeaves id is no longer a leaf',
    );
  });

  test('Group Dynamics is the only group-only section, directly under '
      'Character State', () {
    expect(desktopSections, isNot(contains('group_dynamics')));
    final dCase = bodyDart.substring(bodyDart.indexOf("case 'character_state':"));
    final dEnd = dCase.indexOf("case 'journal_memory':");
    final dBlock = dCase.substring(0, dEnd);
    expect(dBlock, contains('GroupDynamicsSection('));
    expect(dBlock.indexOf('GroupDynamicsSection('), greaterThan(dBlock.indexOf('CharacterStateGroup(')));

    final wCase = _webStateCase(web);
    final dyn = wCase.indexOf('group-dynamics');
    expect(dyn, greaterThan(wCase.indexOf('className="state-time"')));
    expect(web, isNot(contains("'group_dynamics',")));
  });

  test('the Memory leaf has the same links, in the same order, and the same '
      'greyed-switch note on both sides', () {
    const dir = 'lib/ui/chat_components/sidebar/journal_memory';
    final panel = _read('$dir/memory_panel.dart');
    final labels = RegExp(r"label:\s*'([^'\n]+?)(?:\$\{|')").allMatches(panel.substring(panel.indexOf('_link(')));
    expect([for (final m in labels) m.group(1)!.trim()].take(3).toList(), [
      'Settings',
      'Sources',
      'Data Bank',
    ], reason: 'the desktop links moved; the PWA order must follow');
    final tsx = _read('web_ui/src/components/ChatToolsMemoryBank.tsx');
    final at = [
      tsx.indexOf('aria-pressed={showSettings}'),
      tsx.indexOf('aria-pressed={showSources}'),
      tsx.indexOf('setShowBank(true)'),
    ];
    expect(at, everyElement(greaterThan(-1)));
    expect(at[0], lessThan(at[1]));
    expect(at[1], lessThan(at[2]));

    final noteSrc = _read('$dir/memory_off_everywhere_note.dart');
    final dartNote = RegExp(r'text =([^;]+);').firstMatch(noteSrc);
    expect(dartNote, isNotNull);
    final dartText = RegExp(r'"([^"]*)"').allMatches(dartNote!.group(1)!).map((m) => m.group(1)).join();
    final webNote = RegExp(
      r'MEMORY_OFF_EVERYWHERE =\s*"([^"]+)"',
    ).firstMatch(_read('web_ui/src/components/ChatToolsMemory.tsx'));
    expect(webNote, isNotNull);
    expect(dartText, webNote!.group(1));
  });

  test('the member editor is the 1:1 editor plus the notice and "In the group", '
      'with Time & Day and Worlds greyed (Chaos is the member\'s own as of '
      'PR 5b)', () {
    final details = File('lib/ui/pages/edit_character_page/edit_character_details_tab.dart').readAsStringSync();
    final order = RegExp(
      r"title: '(Identity|Voice|Personality & World|Advanced Prompts)'|"
      r'IdentityChipLists\(|EditCharacterRealismSection\(|'
      r'GroupMemberSection\(|groupMemberNotice\(|characterInGroupsNote\(',
    ).allMatches(details).map((m) => m.group(0)!).toList();
    expect(order, [
      'groupMemberNotice(',
      'characterInGroupsNote(',
      "title: 'Identity'",
      "title: 'Voice'",
      "title: 'Personality & World'",
      "title: 'Advanced Prompts'",
      'IdentityChipLists(',
      'EditCharacterRealismSection(',
      'GroupMemberSection(',
    ], reason: 'member mode adds the notice first and its section last');
    final realism = File('lib/ui/pages/edit_character_page/edit_character_realism_section.dart').readAsStringSync();
    expect(realism, contains('timeDayLockedTooltip'));
    expect(realism, isNot(contains('chaosLockedTooltip')));
    expect(
      File('lib/ui/pages/edit_character_page/edit_character_page.dart').readAsStringSync(),
      isNot(contains('member_group_view')),
      reason: 'there is no member-only twin of the editor',
    );
  });

  test('Edit group has the 1:1 editor\'s four tabs and the spec\'s Details '
      'sections in order', () {
    final tabs = File('lib/ui/pages/edit_character_page/edit_character_scaffold.dart').readAsStringSync();
    expect(RegExp(r"text: '(\w+)'").allMatches(tabs).map((m) => m.group(1)).toList(), [
      'Details',
      'Dialogue',
      'Lorebook',
      'Worlds',
    ]);
    final page = File('lib/ui/pages/edit_group_page.dart').readAsStringSync();
    expect(page, contains('EditCharacterScaffold('));
    final tab = File('lib/ui/pages/edit_group/edit_group_details_tab.dart').readAsStringSync();
    expect(RegExp(r'(Edit\w+Card)\(').allMatches(tab).map((m) => m.group(1)).toList(), [
      'EditGroupIdentityCard',
      'EditGroupTurnsCard',
      'EditGroupVoiceCard',
      'EditGroupPersonalityCard',
      'EditGroupAdvancedPromptsCard',
      'EditGroupTagsCard',
      'EditGroupRealismCard',
      'EditGroupStatsCard',
    ]);
  });

  test('Edit group and the member editor list the same sections in the same '
      'order on desktop and web', () {
    final dartGroup = [
      for (final m in RegExp(r"title: '([^']+)'").allMatches(
        File('lib/ui/pages/edit_group/edit_group_cast_cards.dart').readAsStringSync() +
            File('lib/ui/pages/edit_group/edit_group_prompt_cards.dart').readAsStringSync() +
            File('lib/ui/pages/edit_group/edit_group_realism_card.dart').readAsStringSync(),
      ))
        m.group(1)!,
    ];
    final tab = File('lib/ui/pages/edit_group/edit_group_details_tab.dart').readAsStringSync();
    const cardTitle = {
      'EditGroupIdentityCard': 'Identity',
      'EditGroupTurnsCard': 'Turns',
      'EditGroupVoiceCard': 'Voice',
      'EditGroupPersonalityCard': 'Personality & World',
      'EditGroupAdvancedPromptsCard': 'Advanced Prompts',
      'EditGroupTagsCard': 'Tags',
      'EditGroupRealismCard': 'Realism Engine',
      'EditGroupStatsCard': 'Your chats together',
    };
    final dartOrder = [for (final m in RegExp(r'(EditGroup\w+Card)\(').allMatches(tab)) cardTitle[m.group(1)]!];
    for (final t in dartOrder) {
      if (t == 'Your chats together') continue;
      expect(dartGroup, contains(t), reason: 'the desktop card titled $t');
    }
    final web = File('web_ui/src/pages/GroupEditPage.tsx').readAsStringSync();
    final webOrder = [
      for (final m in RegExp(
        r'section-label">([^<]+)</h3>|<summary>([^<]+)</summary>|(CharacterStatsCard\s+characterId)',
      ).allMatches(web))
        (m.group(1) ?? m.group(2) ?? 'Your chats together').replaceAll('&amp;', '&'),
    ];
    final webDetails = webOrder.takeWhile((t) => t != 'First Message').toList();
    expect(webDetails, dartOrder);

    final dartMember = [
      for (final m in RegExp(
        r"groupMemberNotice\(|title: '(Identity|Voice|Personality & World|Advanced Prompts)'|"
        r'EditCharacterRealismSection\(|GroupMemberSection\(',
      ).allMatches(File('lib/ui/pages/edit_character_page/edit_character_details_tab.dart').readAsStringSync()))
        m.group(1) ?? m.group(0)!,
    ];
    final webChar = File('web_ui/src/pages/CharacterEditPage.tsx').readAsStringSync();
    final webMember = [
      for (final m in RegExp(
        r'data-testid="group-member-notice"|section-label">(Identity|Voice|Personality &amp; World)</h3>|<summary>(Advanced Prompts)</summary>|<RealismFormSection|<GroupMemberSection',
      ).allMatches(webChar))
        m.group(1)?.replaceAll('&amp;', '&') ??
            m.group(2) ??
            (m.group(0)!.contains('notice')
                ? 'groupMemberNotice('
                : m.group(0)!.contains('Realism')
                ? 'EditCharacterRealismSection('
                : 'GroupMemberSection('),
    ];
    expect(dartMember.first, 'groupMemberNotice(');
    expect(dartMember.last, 'GroupMemberSection(');
    expect(webMember, [
      'groupMemberNotice(',
      'Identity',
      'Voice',
      'Personality & World',
      'Advanced Prompts',
      'EditCharacterRealismSection(',
      'GroupMemberSection(',
    ]);
    expect(dartMember, webMember);
  });

  test('the milestone card and Moments: same words, same order, one wire '
      '(Boons & Bogies §7)', () {
    String code(String path) => File(path)
        .readAsStringSync()
        .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
        .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
    final dartCard = code('lib/ui/widgets/milestone/milestone_card.dart');
    final webCard = code('web_ui/src/components/milestone/MilestoneCard.tsx');
    int at(String src, String marker, String file) {
      final i = src.indexOf(marker);
      if (i < 0) fail('$file lost "$marker"');
      return i;
    }

    for (final (a, b) in [("'Milestone'", "'MASTER'"), ("'MASTER'", "'Reject'"), ("'Reject'", "'Accept'")]) {
      expect(
        at(dartCard, a, 'milestone_card.dart') < at(dartCard, b, 'milestone_card.dart'),
        isTrue,
        reason: 'desktop: $a before $b',
      );
    }
    int jsx(String word) {
      final m = RegExp('>\\s*$word\\s*<').firstMatch(webCard);
      if (m == null) fail('MilestoneCard.tsx lost the "$word" text');
      return m.start;
    }

    for (final (a, b) in [('(?:</span>\\s*)?Milestone', 'MASTER'), ('MASTER', 'Reject'), ('Reject', 'Accept')]) {
      expect(jsx(a) < jsx(b), isTrue, reason: 'web: $a before $b');
    }
    expect(dartCard, contains("'Close'"));
    expect(webCard, contains('Close'));

    final dartMoments = File('lib/ui/widgets/milestone/moments_section.dart').readAsStringSync();
    final webMoments = File('web_ui/src/components/milestone/Moments.tsx').readAsStringSync();
    for (final word in ['ASKS', 'Reject', 'Accept', 'Replay', ' new']) {
      expect(dartMoments, contains(word), reason: 'desktop Moments: $word');
      expect(webMoments, contains(word), reason: 'web Moments: $word');
    }

    final view = File('lib/services/chat/doors/realism/milestone_view.dart').readAsStringSync();
    final toJson = view.substring(view.indexOf('toJson() => {'));
    final dartKeys = RegExp(r"'(\w+)':").allMatches(toJson.substring(0, toJson.indexOf('};'))).map((m) => m[1]);
    final types = File('web_ui/src/components/milestone/milestoneTypes.ts').readAsStringSync();
    final start = types.indexOf('interface MilestoneViewJson');
    final iface = types.substring(start, types.indexOf('}', start));
    final webKeys = RegExp(r'^\s+(\w+):', multiLine: true).allMatches(iface).map((m) => m[1]);
    expect(webKeys.toSet(), dartKeys.toSet());
  });
}
