// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_adult_lock_banner.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_verify_banner.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_pick_step.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_upload/stoop_upload.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_wizard_steps.dart';

class StoopUploadPage extends StatefulWidget {
  final CharacterCard? updateCharacter;
  final GroupChat? updateGroup;
  final String? updateStoopId;

  final bool initialNsfw;

  final String? initialOriginalCreator;

  final bool initialCommentsEnabled;

  final String? initialName;
  final String? initialSummary;

  const StoopUploadPage({
    super.key,
    this.updateCharacter,
    this.updateGroup,
    this.updateStoopId,
    this.initialNsfw = false,
    this.initialOriginalCreator,
    this.initialName,
    this.initialSummary,
    this.initialCommentsEnabled = false,
  });

  bool get isUpdate => updateStoopId != null && (updateCharacter != null || updateGroup != null);

  @override
  State<StoopUploadPage> createState() => _StoopUploadPageState();
}

class _StoopUploadPageState extends State<StoopUploadPage> {
  static const _steps = ['Pick', 'Details', 'Content', 'Review'];

  static const _maxTags = 20;

  int _currentStep = 0;
  CharacterCard? _selected;
  GroupChat? _selectedGroup; // set instead of _selected when sharing a group
  World? _selectedWorld; // set when sharing a place (.fpworld) — see below

  List<GroupMember>? _groupMembers;
  final _name = TextEditingController();
  final _summary = TextEditingController();
  final _originalCreator = TextEditingController();
  final _tagInput = TextEditingController();

  List<String> _tagPool = [];

  List<String> _tags = [];

  final _adult = StoopAdultFlag();
  bool _commentsEnabled = false;
  bool _standardsAck = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _summary.dispose();
    _originalCreator.dispose();
    _tagInput.dispose();
    super.dispose();
  }

  void _setSummaryFrom(String text) {
    final desc = text.trim();
    if (desc.length <= 280) {
      _summary.text = desc;
    } else {
      var cut = desc.substring(0, 279);
      final lastSpace = cut.lastIndexOf(' ');
      if (lastSpace > 200) cut = cut.substring(0, lastSpace);
      _summary.text = '${cut.trimRight()}…';
    }
  }

  void _selectGroup(GroupChat group) {
    setState(() => _applyGroupSelection(group));
  }

  void _applyGroupSelection(GroupChat group) {
    _selectedGroup = group;
    _selected = null;
    _selectedWorld = null;
    _name.text = group.name;
    _setSummaryFrom(group.scenario); // groups have no description; seed scenario
    _tagPool = [];
    _tags = [];
    _groupMembers = null;
    _adult.reconcile(forced: false); // no cast known yet
    context.read<GroupChatRepository>().getMembersForGroup(group.id).then((m) {
      if (!mounted || _selectedGroup?.id != group.id) return;
      setState(() {
        _groupMembers = m;
        _adult.reconcile(forced: _forcedAdult);
      });
    });
  }

  @override
  void initState() {
    super.initState();
    final uc = widget.updateCharacter;
    final ug = widget.updateGroup;
    if (uc != null) {
      _adult.setByAuthor(widget.initialNsfw); // the post's own flag, not the rule
      _applySelection(uc);
      _currentStep = 1;
    } else if (ug != null) {
      _adult.setByAuthor(widget.initialNsfw);
      _applyGroupSelection(ug); // group force lands when the members do
      _currentStep = 1;
    }
    if (widget.initialName?.trim().isNotEmpty ?? false) {
      _name.text = widget.initialName!.trim();
    }
    if (widget.initialSummary?.trim().isNotEmpty ?? false) {
      _summary.text = widget.initialSummary!.trim();
    }
    _originalCreator.text = widget.initialOriginalCreator ?? '';
    if (widget.updateStoopId != null) {
      _commentsEnabled = StoopCommentsOptIn.instance.published(
        widget.updateStoopId!,
        fromCard: widget.initialCommentsEnabled,
      );
    } else {
      _commentsEnabled = widget.initialCommentsEnabled;
    }
  }

  void _select(CharacterCard card) {
    setState(() => _applySelection(card));
  }

  void _applySelection(CharacterCard card) {
    _selected = card;
    _selectedGroup = null;
    _groupMembers = null;
    _selectedWorld = null;
    _adult.reconcile(forced: _forcedAdult);
    _name.text = card.title.trim().isNotEmpty ? card.title.trim() : card.name;
    _setSummaryFrom(card.description);
    final seen = <String>{};
    final pool = <String>[];
    for (final t in card.tags) {
      final tt = t.trim();
      if (tt.isNotEmpty && seen.add(tt)) pool.add(tt);
    }
    _tagPool = pool;
    _tags = pool.take(_maxTags).toList();
  }

  StoopCompleteness? _selectedCompleteness() {
    final card = _selected;
    if (card != null) {
      return StoopCardCompleteness.assess(card.toJson(), 'SOLO');
    }
    final group = _selectedGroup;
    if (group != null) {
      return StoopCardCompleteness.assess({
        'name': group.name,
        'first_message': group.firstMessage,
        'scenario': group.scenario,
        'system_prompt': group.systemPrompt,
        'members': const [
          {'name': '_', 'description': '_'},
        ],
      }, 'GROUP');
    }
    final world = _selectedWorld;
    if (world != null) {
      try {
        final repo = context.read<WorldRepository>();
        final envelope = repo.fpWorldJson(world);
        return StoopCardCompleteness.assess(envelope, 'WORLD');
      } catch (_) {
        return StoopCardCompleteness.assess({'name': world.name, 'biome': const <String, dynamic>{}}, 'WORLD');
      }
    }
    return null;
  }

  String? _worldShareNote() {
    final world = _selectedWorld;
    if (world == null) return null;
    try {
      final envelope = context.read<WorldRepository>().fpWorldJson(world);
      return stoopWorldShareNote(envelope, ridesUpstream: world.parentWorldId != null);
    } catch (_) {
      return null;
    }
  }

  bool get _forcedAdult => stoopForcesAdult(_selected, _groupMembers);

  bool get _castPending => _selectedGroup != null && _groupMembers == null;

  void _applyWorldSelection(World world) {
    _selectedWorld = world;
    _selected = null;
    _selectedGroup = null;
    _groupMembers = null;
    _adult.reconcile(forced: false);
    _name.text = world.name;
    _setSummaryFrom(world.description);
    _tagPool = [];
    _tags = [];
  }

  bool get _canAdvance {
    switch (_currentStep) {
      case 0:
        return _selected != null || _selectedGroup != null || _selectedWorld != null;
      case 1:
        return _name.text.trim().isNotEmpty && _summary.text.trim().isNotEmpty;
      case 2:
        final comp = _selectedCompleteness();
        return _standardsAck && !(comp?.incomplete ?? false);
      case 3:
        final comp = _selectedCompleteness();
        return !(comp?.incomplete ?? false);
      default:
        return true;
    }
  }

  void _next() {
    if (!_canAdvance) return;
    if (_currentStep < _steps.length - 1) {
      setState(() => _currentStep++);
    } else {
      _publish();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: stoopBg0(context),
      appBar: AppBar(
        backgroundColor: stoopBg0(context),
        foregroundColor: stoopCream(context),
        elevation: 0,
        shape: Border(bottom: BorderSide(color: stoopBorder(context))),
        title: Text(
          widget.isUpdate ? 'Update character' : 'Share to The Stoop',
          style: stoopDisplay(context, size: 19),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: StoopWizardSteps(steps: _steps, current: _currentStep),
          ),
        ),
      ),
      body: Column(
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: StoopVerifyBanner()),
          Expanded(
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _stepBody()),
          ),
        ],
      ),
      bottomNavigationBar: _navButtons(),
    );
  }

  Widget _stepBody() {
    switch (_currentStep) {
      case 0:
        return StoopPickStep(
          selectedCard: _selected,
          selectedGroup: _selectedGroup,
          selectedWorldId: _selectedWorld?.id,
          onSelectCard: _select,
          onSelectGroup: _selectGroup,
          onSelectWorld: (w) => setState(() => _applyWorldSelection(w)),
        );
      case 1:
        return StoopUploadDetailsStep(
          selectedCharacterName: _selected?.name,
          name: _name,
          summary: _summary,
          originalCreator: _originalCreator,
          tagInput: _tagInput,
          tagPool: _tagPool,
          tags: _tags,
          maxTags: _maxTags,
          onChanged: () => setState(() {}),
          onToggleTag: _toggleTag,
          onAddTag: _addTag,
        );
      case 2:
        return StoopUploadContentStep(
          completeness: _selectedCompleteness(),
          forcedAdult: _forcedAdult,
          adultValue: _adult.value,
          castPending: _castPending,
          commentsEnabled: _commentsEnabled,
          standardsAck: _standardsAck,
          onAdultChanged: (v) => setState(() => _adult.setByAuthor(v)),
          onCommentsChanged: (v) => setState(() => _commentsEnabled = v),
          onStandardsAckChanged: (v) => setState(() => _standardsAck = v ?? false),
        );
      default:
        return StoopUploadReviewStep(
          selectedCard: _selected,
          selectedGroup: _selectedGroup,
          selectedWorld: _selectedWorld,
          shareNote: _worldShareNote(),
          completeness: _selectedCompleteness(),
          name: _name.text.trim(),
          summary: _summary.text.trim(),
          originalCreator: _originalCreator.text.trim(),
          adultValue: _adult.value,
          forcedAdult: _forcedAdult,
          tags: _tags,
          error: _error,
        );
    }
  }

  void _toggleTag(String t) {
    setState(() => stoopUploadToggleTag(_tags, t, _maxTags));
  }

  void _addTag(String raw) {
    setState(() => stoopUploadAddTag(pool: _tagPool, tags: _tags, raw: raw, max: _maxTags));
  }

  Future<void> _publish() {
    return StoopUploadPublisher(
      context: context,
      name: _name,
      summary: _summary,
      originalCreator: _originalCreator,
      adult: _adult,
      tags: _tags,
      commentsEnabled: _commentsEnabled,
      isUpdate: widget.isUpdate,
      updateStoopId: widget.updateStoopId,
      onStart: () => setState(() {
        _busy = true;
        _error = null;
      }),
      onError: (msg) => setState(() => _error = msg),
      onAdultForced: () => setState(() => _adult.reconcile(forced: true)),
      onIdle: () => setState(() => _busy = false),
    ).publish(card: _selected, group: _selectedGroup, world: _selectedWorld);
  }

  Widget _navButtons() {
    return StoopUploadNavBar(
      showBack: _currentStep > (widget.isUpdate ? 1 : 0),
      isLast: _currentStep == _steps.length - 1,
      busy: _busy,
      canAdvance: _canAdvance,
      onBack: () => setState(() => _currentStep--),
      onNext: _next,
    );
  }
}
