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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/ui/pages/home/enhance/enhance_review_porch_life.dart';
import 'package:front_porch_ai/ui/pages/home/enhance/review/enhance_review_sections.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

({List<String> greetings, List<GreetingRealismSeed?> seeds}) compactAcceptedEnhanceGreetings(
  List<String> acceptedAlts,
  List<GreetingRealismSeed?>? authoredSeeds,
) => compactRewrittenGreetingAlts(acceptedAlts, authoredSeeds);

class EnhanceReviewBody extends StatefulWidget {
  const EnhanceReviewBody({
    super.key,
    required this.original,
    required this.enhanced,
    required this.selection,
    this.showIntimate = false,
  });

  final CharacterCard original;
  final CharacterCard enhanced;
  final EnhanceSelection selection;

  final bool showIntimate;

  @override
  State<EnhanceReviewBody> createState() => EnhanceReviewBodyState();
}

class EnhanceReviewBodyState extends State<EnhanceReviewBody> {
  final _controllers = <String, TextEditingController>{};
  final _use = <String, bool>{};
  late final List<bool> _useLoreEntry;
  late List<String> _porchAmbitions;
  late List<String> _porchLikes;
  late List<String> _porchDislikes;
  late List<String> _porchWorn;
  late List<String> _porchCarrying;
  late List<String> _porchIntimateInto;
  late List<String> _porchIntimateNotInto;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    void field(String key, bool selected, String newValue) {
      if (!selected) return;
      _controllers[key] = TextEditingController(text: newValue);
      _use[key] = newValue.trim().isNotEmpty;
    }

    field('description', widget.selection.description, widget.enhanced.description);
    field('personality', widget.selection.personality, widget.enhanced.personality);
    field('exampleDialogue', widget.selection.exampleDialogue, widget.enhanced.mesExample);
    field('scenario', widget.selection.scenario, widget.enhanced.scenario);
    if (widget.selection.greetings) {
      field('firstMessage', true, widget.enhanced.firstMessage);
      for (var i = 0; i < widget.enhanced.alternateGreetings.length; i++) {
        field('alt$i', true, widget.enhanced.alternateGreetings[i]);
      }
      _use['greetings'] =
          widget.enhanced.firstMessage.trim().isNotEmpty ||
          widget.enhanced.alternateGreetings.any((g) => g.trim().isNotEmpty);
    }
    _useLoreEntry = List.filled(widget.enhanced.lorebook?.entries.length ?? 0, true);
    final proposed = porchLifeIdentityOf(widget.enhanced.frontPorchExtensions);
    _porchAmbitions = List<String>.from(proposed.ambitions);
    _porchLikes = List<String>.from(proposed.likes);
    _porchDislikes = List<String>.from(proposed.dislikes);
    _porchWorn = List<String>.from(proposed.worn);
    _porchCarrying = List<String>.from(proposed.carrying);
    _porchIntimateInto = List<String>.from(proposed.intimateInto);
    _porchIntimateNotInto = List<String>.from(proposed.intimateNotInto);
    if (widget.selection.porchLife) {
      _use['porchLife'] = !proposed.isEmpty;
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<CharacterCard?> save() async {
    if (_saving) return null;
    setState(() => _saving = true);
    try {
      final repo = Provider.of<CharacterRepository>(context, listen: false);
      final folders = Provider.of<FolderService>(context, listen: false);
      final copy = await repo.duplicateCharacter(
        widget.original,
        newNameOverride: '${widget.original.name} (Enhanced)',
      );
      if (copy == null) {
        throw Exception('could not create the new character');
      }
      await folders.inheritFolder(widget.original.imagePath, copy.imagePath);

      String accepted(String key, String fallback) => (_use[key] ?? false) ? _controllers[key]!.text.trim() : fallback;

      copy.description = accepted('description', copy.description);
      copy.personality = accepted('personality', copy.personality);
      copy.mesExample = accepted('exampleDialogue', copy.mesExample);
      copy.scenario = accepted('scenario', copy.scenario);
      if (widget.selection.greetings && (_use['greetings'] ?? false)) {
        copy.firstMessage = _controllers['firstMessage']!.text.trim();
        final ext = copy.frontPorchExtensions;
        final greetingPairs = compactAcceptedEnhanceGreetings([
          for (var i = 0; i < widget.enhanced.alternateGreetings.length; i++) _controllers['alt$i']!.text,
        ], widget.enhanced.frontPorchExtensions?.greetingSeeds);
        copy.alternateGreetings = greetingPairs.greetings;
        if (ext != null) {
          ext.greetingSeeds = greetingPairs.seeds;
        } else if (greetingPairs.seeds.isNotEmpty) {
          copy.frontPorchExtensions = FrontPorchExtensions(greetingSeeds: greetingPairs.seeds);
        }
        stampGreetingRecipe(copy, readGreetingRecipe(widget.enhanced) ?? const GreetingRecipe());
      }
      final loreEntries = widget.enhanced.lorebook?.entries ?? [];
      final keptLore = [
        for (var i = 0; i < loreEntries.length; i++)
          if (_useLoreEntry[i]) loreEntries[i],
      ];
      if (keptLore.isNotEmpty) {
        final book = copy.lorebook;
        if (book == null) {
          copy.lorebook = Lorebook(entries: List.of(keptLore));
        } else {
          book.entries = mergeLorebookEntries(book.entries, keptLore);
        }
      }
      if (widget.selection.porchLife && (_use['porchLife'] ?? false)) {
        copy.frontPorchExtensions = applyPorchLifeProposal(
          copy.frontPorchExtensions,
          PorchLifeIdentity(
            ambitions: _porchAmbitions,
            likes: _porchLikes,
            dislikes: _porchDislikes,
            worn: _porchWorn,
            carrying: _porchCarrying,
            intimateInto: _porchIntimateInto,
            intimateNotInto: _porchIntimateNotInto,
          ),
        );
      }

      await repo.updateCharacter(copy);
      if (mounted) setState(() => _saving = false);
      return copy;
    } catch (e) {
      if (!mounted) return null;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save the enhanced character: $e')));
      return null;
    }
  }

  Widget _fieldSection(String title, String key, String oldValue) {
    return EnhanceReviewFieldSection(
      title: title,
      use: _use[key] ?? false,
      onUseChanged: (v) => setState(() => _use[key] = v),
      oldValue: oldValue,
      controller: _controllers[key]!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      if (widget.selection.description) _fieldSection('Description', 'description', widget.original.description),
      if (widget.selection.personality) _fieldSection('Personality', 'personality', widget.original.personality),
      if (widget.selection.exampleDialogue)
        _fieldSection('Example dialogue', 'exampleDialogue', widget.original.mesExample),
      if (widget.selection.scenario) _fieldSection('Scenario', 'scenario', widget.original.scenario),
      if (widget.selection.greetings)
        EnhanceReviewGreetingsSection(
          use: _use['greetings'] ?? false,
          onUseChanged: (v) => setState(() => _use['greetings'] = v),
          originalFirstMessage: widget.original.firstMessage,
          firstMessageController: _controllers['firstMessage']!,
          altControllers: [for (var i = 0; i < widget.enhanced.alternateGreetings.length; i++) _controllers['alt$i']!],
        ),
      if (widget.selection.lorebook && (widget.enhanced.lorebook?.entries.isNotEmpty ?? false))
        EnhanceReviewLorebookSection(
          entries: widget.enhanced.lorebook!.entries,
          useEntry: _useLoreEntry,
          onUseEntryChanged: (i, v) => setState(() => _useLoreEntry[i] = v),
        ),
      if (widget.selection.porchLife)
        EnhancePorchLifeReview(
          use: _use['porchLife'] ?? false,
          onUseChanged: (v) => setState(() => _use['porchLife'] = v),
          before: porchLifeIdentityOf(widget.original.frontPorchExtensions),
          ambitions: _porchAmbitions,
          onAmbitions: (v) => setState(() => _porchAmbitions = v),
          likes: _porchLikes,
          onLikes: (v) => setState(() => _porchLikes = v),
          dislikes: _porchDislikes,
          onDislikes: (v) => setState(() => _porchDislikes = v),
          worn: _porchWorn,
          onWorn: (v) => setState(() => _porchWorn = v),
          carrying: _porchCarrying,
          onCarrying: (v) => setState(() => _porchCarrying = v),
          intimateInto: _porchIntimateInto,
          onIntimateInto: (v) => setState(() => _porchIntimateInto = v),
          intimateNotInto: _porchIntimateNotInto,
          onIntimateNotInto: (v) => setState(() => _porchIntimateNotInto = v),
          showIntimate: widget.showIntimate,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Nothing is saved yet. Edit anything below, untick what you don\'t '
          'want, then save to add the enhanced copy to your library. Your '
          'original ${widget.original.name} stays exactly as-is either way.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context)),
        ),
        const SizedBox(height: 12),
        ...sections,
        const SizedBox(height: 24),
      ],
    );
  }
}
