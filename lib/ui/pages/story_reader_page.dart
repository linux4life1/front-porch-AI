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
import 'package:audioplayers/audioplayers.dart';
import 'package:front_porch_ai/ui/widgets/custom_page_flip.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/ui/pages/story_reader/story_reader.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class StoryReaderPage extends StatefulWidget {
  final String projectId;

  final bool embedded;
  final VoidCallback? onToggleSidebar;

  const StoryReaderPage({super.key, required this.projectId, this.embedded = false, this.onToggleSidebar});

  @override
  State<StoryReaderPage> createState() => _StoryReaderPageState();
}

class _StoryReaderPageState extends State<StoryReaderPage> {
  final _flipKey = GlobalKey<CustomPageFlipState>();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentPage = 0;
  List<BookPage>? _pages; // Null when not yet calculated
  BoxConstraints? _lastConstraints;
  TextScaler? _lastScaler;
  EdgeInsets? _lastPadding;
  bool _isFirstLoad = true;
  bool _lastIsTwoPageSpread = false;

  AudioPlayer? _ambientPlayer;
  AudioPlayer? _sfxPlayer;
  bool _isAudioPlaying = true;
  bool _isAudioMuted = true; // explicitly muted by default per user request

  final _readAlong = StoryReadAlong();
  SpokenWord? _bookmark;
  late final void Function(SpokenWord?) _saveBookmark;
  bool _resumeAvailable = false;

  final _scroll = StoryScrollTracker();
  int _scrollChapter = 0;
  bool _hudHidden = false;
  bool _scrollRestored = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<StorageService>().ttsSettings;
    final prefs = settings.prefs;
    final key = settings.k('story_narration_${widget.projectId}');
    final saved = prefs?.getStringList(key)?.map(int.tryParse).whereType<int>().toList();
    if (saved != null && saved.length == 3) {
      _bookmark = (act: saved[0], scene: saved[1], start: saved[2], end: saved[2]);
      _resumeAvailable = true;
    }
    _saveBookmark = (mark) {
      if (mark == null) {
        prefs?.remove(key);
      } else {
        prefs?.setStringList(key, [mark.act, mark.scene, mark.start].map((v) => v.toString()).toList());
      }
    };
    _initAudio();
  }

  Future<void> _initAudio() async {
    final ambient = await AudioPlayback.create();
    final sfx = await AudioPlayback.create();
    if (!mounted) {
      await ambient?.dispose();
      await sfx?.dispose();
      return;
    }
    _ambientPlayer = ambient;
    _sfxPlayer = sfx;
    if (ambient == null) return;
    try {
      await ambient.setReleaseMode(ReleaseMode.loop);
      final assetSource = AssetSource('audio/ambient_reading.wav');
      await ambient.setSource(assetSource);
      await ambient.setVolume(0.3);
      if (_isAudioPlaying && !_isAudioMuted) {
        await ambient.resume();
      }
    } catch (e) {
      debugPrint('[StoryReader] Audio init error: $e');
    }
  }

  Future<void> _playPageTurn() async {
    if (_isAudioMuted) return;
    try {
      await _sfxPlayer?.play(AssetSource('audio/page_turn.wav'), volume: 0.5);
    } catch (_) {
      /* no-op */
    }
  }

  void _toggleAudio() {
    setState(() {
      _isAudioMuted = !_isAudioMuted;
      if (_isAudioMuted) {
        _ambientPlayer?.pause();
      } else if (_isAudioPlaying) {
        _ambientPlayer?.resume();
      }
    });
  }

  @override
  void dispose() {
    _ambientPlayer?.dispose();
    _sfxPlayer?.dispose();
    _saveBookmark(_bookmark);
    _readAlong.dispose();
    _scroll.dispose();
    super.dispose();
  }

  StoryRepository get _repo => Provider.of<StoryRepository>(context, listen: false);

  void _buildPages(BoxConstraints constraints, bool isTwoPageSpread) {
    final scaler = MediaQuery.textScalerOf(context);
    final padding = MediaQuery.paddingOf(context);
    if (_pages != null && _lastConstraints == constraints && _lastScaler == scaler && _lastPadding == padding) {
      return; // Already built for this size
    }
    _lastScaler = scaler;
    _lastPadding = padding;
    _lastConstraints = constraints;
    _pages = paginateStory(
      project: _repo.getById(widget.projectId),
      constraints: constraints,
      isTwoPageSpread: isTwoPageSpread,
      viewPadding: padding,
      scaler: scaler,
    );
  }

  int _getFlipPageCount() {
    if (_pages == null) return 0;
    return flipPageCountFor(_pages!, _lastConstraints!.maxWidth);
  }

  int? _followingPage;

  List<ReadingSection> _sections(StoryProject project) {
    if (project.readerMode == 'scroll') {
      return [
        for (final ref in storyChapters(project).skip(_bookmark == null ? _scrollChapter : 0))
          (
            page: BookPage(type: BookPageType.prose, title: ref.scene.title, body: '', actIndex: ref.act, sceneIndex: ref.index),
            text: project.sceneText(ref.act, ref.index),
            directions: StoryNarrationService.directionsFor(project, ref.act, ref.index, scroll: true),
          ),
      ];
    }
    final result = <ReadingSection>[];
    final first = _bookmark != null ? 0 : _currentPage * (_lastIsTwoPageSpread ? 2 : 1);
    for (final page in _pages!.skip(first)) {
      if (page.type == BookPageType.prose) {
        if (result.isNotEmpty && page.sceneOffset > 0 && result.last.page.sceneIndex == page.sceneIndex && result.last.page.actIndex == page.actIndex) continue;
        result.add((
          page: page,
          directions: StoryNarrationService.directionsFor(project, page.actIndex!, page.sceneIndex!),
          text: StoryNarrationService.sceneText(project, page.actIndex!, page.sceneIndex!),
        ));
      } else {
        result.add((
          page: page,
          directions: const <int, StoryDialogue>{},
          text: [page.title, page.subtitle ?? '', page.body].where((t) => t.isNotEmpty).join('. '),
        ));
      }
    }
    return result;
  }

  void _follow(BookPage page, int offset) {
    if (!mounted) return;
    final flip = _flipKey.currentState;
    if (flip == null) {
      if (offset != 0) return;
      final project = _repo.getById(widget.projectId);
      if (project == null) return;
      final i = storyChapters(project).indexWhere((r) => r.act == page.actIndex && r.index == page.sceneIndex);
      if (i >= 0 && i != _scrollChapter) _scroll.jumpToChapter(i);
      return;
    }
    final pages = _pages!;
    final index = pages.lastIndexWhere((p) => p.type == page.type && p.actIndex == page.actIndex && p.sceneIndex == page.sceneIndex && p.sceneOffset <= offset);
    if (index < 0) return;
    final dest = _lastIsTwoPageSpread ? index ~/ 2 : index;
    if (dest == _currentPage || dest == _followingPage) return;
    _followingPage = dest;
    if (dest == _currentPage + 1) {
      flip.nextPage();
    } else {
      flip.goToPage(dest);
    }
  }

  Future<void> _startReadAlong() async {
    if (_readAlong.isReading || _pages == null) return;
    final tts = Provider.of<TtsService>(context, listen: false);
    final storage = Provider.of<StorageService>(context, listen: false);
    if (!storage.ttsSettings.ttsEnabled) {
      await showVoiceOffDialog(context);
      return;
    }
    if (!await AudioPlayback.available()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(AudioPlayback.missingMessage)));
      }
      return;
    }
    if (!mounted || _readAlong.isReading) return;
    final project = _repo.getById(widget.projectId);
    if (project == null) return;
    try {
      final sections = _sections(project);
      final mark = _bookmark;
      int? offset;
      if (mark != null) {
        final index = sections.indexWhere((s) => s.page.type == BookPageType.prose && s.page.actIndex == mark.act && s.page.sceneIndex == mark.scene);
        if (index >= 0 && mark.start >= 0 && mark.start < sections[index].text.length) {
          sections.removeRange(0, index);
          offset = mark.start;
        } else {
          _bookmark = null;
          sections
            ..clear()
            ..addAll(_sections(project));
        }
      }
      await _readAlong.run(
        resumeOffset: offset,
        bookmark: (mark) {
          _bookmark = mark;
          _resumeAvailable = mark != null;
          if (mark == null) _saveBookmark(null);
        },
        tts: tts,
        cast: project.cast,
        sections: sections,
        follow: _follow,
        changed: () {
          if (mounted) setState(() {});
        },
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Read aloud failed: $error')));
    }
  }

  Future<void> _pauseReading({bool stop = false}) async {
    if (_readAlong.preparing) {
      _readAlong.stop();
      if (mounted) setState(() {});
      return;
    }
    try {
      await _readAlong.togglePause(() {
        if (mounted) setState(() {});
      }, stopOnly: stop);
      _saveBookmark(_bookmark);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Playback failed: $error')));
    }
  }

  void _stopReadAlong() {
    _bookmark = null;
    _resumeAvailable = false;
    _saveBookmark(null);
    _followingPage = null;
    _readAlong.stop();
    if (mounted) setState(() {});
  }

  Future<void> _exportStory() async {
    final project = _repo.getById(widget.projectId);
    if (project == null) return;
    await exportStoryText(context, project);
  }

  Future<void> _setReaderMode(StoryProject project, String mode) async {
    if (_readAlong.isReading) {
      _saveBookmark(_bookmark);
      _readAlong.stop();
    }
    project.readerMode = mode;
    await _repo.saveProject(project);
    setState(() => _hudHidden = false);
  }

  void _saveScroll(StoryProject project) {
    final recorded = _scroll.recordProgress(project, () {
      if (!mounted) return;
      _repo.saveProject(project);
    });
    if (!recorded) return;
    _updateVisibleChapter();
  }

  void _updateVisibleChapter() {
    final visible = _scroll.visibleChapter();
    if (visible != _scrollChapter) setState(() => _scrollChapter = visible);
  }

  void _onTocSelect(int pageIndex, int flipPage) {
    if (_readAlong.isReading || _resumeAvailable) _stopReadAlong();
    Navigator.pop(context); // Close drawer
    if (_flipKey.currentState == null) {
      final page = _pages![pageIndex.clamp(0, _pages!.length - 1)];
      final act = page.actIndex;
      final scene = page.sceneIndex;
      if (act != null && scene != null) {
        final project = _repo.getById(widget.projectId);
        if (project != null) {
          final chapters = storyChapters(project);
          final i = chapters.indexWhere((c) => c.act == act && c.index == scene);
          if (i >= 0) _scroll.jumpToChapter(i);
        }
      }
      return;
    }
    setState(() => _currentPage = flipPage);
    _flipKey.currentState?.goToPage(flipPage);
  }

  void _onPageFlipped(int pageNumber, bool isTwoPageSpread) {
    if ((_readAlong.isReading || (_resumeAvailable && pageNumber != _currentPage)) && pageNumber != _followingPage) _stopReadAlong();
    _followingPage = null;
    setState(() {
      _currentPage = pageNumber;
    });

    final repo = _repo;
    final project = repo.getById(widget.projectId);
    if (project != null) {
      project.lastReadPageIndex = isTwoPageSpread ? pageNumber * 2 : pageNumber;
      repo.saveProject(project);
    }
  }

  Widget _tocDrawer(StoryProject? project, bool isTwoPageSpread) =>
      StoryTocDrawer(project: project, pages: _pages, isTwoPageSpread: isTwoPageSpread, currentPage: _currentPage, onSelect: _onTocSelect);

  PreferredSizeWidget _studioBar(StoryProject project, String where) => StoryReaderBar(
    project: project,
    where: where,
    embedded: widget.embedded,
    onToggleSidebar: widget.onToggleSidebar,
    onReaderModeSelected: (m) => _setReaderMode(project, m),
    onOpenContents: () => _scaffoldKey.currentState?.openEndDrawer(),
    isAudioMuted: _isAudioMuted,
    onToggleAudio: _toggleAudio,
    onExport: _exportStory,
    isReadingAlong: _readAlong.isReading && !_readAlong.stopped,
    preparing: _readAlong.preparing,
    resume: _readAlong.paused || (!_readAlong.isReading && _resumeAvailable),
    onReadAloud: _readAlong.isReading ? _pauseReading : _startReadAlong,
    onStopReadAlong: () => _pauseReading(stop: true),
  );

  Widget _buildScrollMode(StoryProject project) {
    final chapters = storyChapters(project);
    _scroll.syncChapterCount(chapters.length);
    if (!_scrollRestored) {
      _scrollRestored = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final controller = _scroll.controller;
        if (!mounted || !controller.hasClients) return;
        final max = controller.position.maxScrollExtent;
        controller.jumpTo(project.readerScroll * max);
        _updateVisibleChapter();
      });
    }
    final chapter = chapters.isEmpty ? null : chapters[_scrollChapter.clamp(0, chapters.length - 1)];
    final percent = _scroll.percent;

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: _tocDrawer(project, _lastConstraints!.maxWidth > 800),
      backgroundColor: StudioColors.bgOf(context),
      appBar: _hudHidden ? null : _studioBar(project, chapter == null ? '' : 'Ch. ${_scrollChapter + 1} · $percent%'),
      body: StoryScrollBody(
        project: project,
        chapters: chapters,
        controller: _scroll.controller,
        chapterKeys: _scroll.chapterKeys,
        scrollChapter: _scrollChapter,
        hudHidden: _hudHidden,
        onToggleHud: () => setState(() => _hudHidden = !_hudHidden),
        onScrolled: () => _saveScroll(project),
        onJumpToChapter: (i) {
          if (_readAlong.isReading || _resumeAvailable) _stopReadAlong();
          _scroll.jumpToChapter(i);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StorySpeechScope(
      notifier: _readAlong.word,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isTwoPageSpread = constraints.maxWidth > 800;
          final previous = _pages;
          _buildPages(constraints, isTwoPageSpread);

          final scrollProject = _repo.getById(widget.projectId);
          if (scrollProject != null && scrollProject.readerMode == 'scroll') {
            return _buildScrollMode(scrollProject);
          }

          final flipCount = _getFlipPageCount();

          if (_isFirstLoad) {
            final saved = scrollProject?.lastReadPageIndex ?? 0;
            _currentPage = isTwoPageSpread ? saved ~/ 2 : saved;
            _isFirstLoad = false;
          } else if (previous != null && !identical(previous, _pages)) {
            final index = _lastIsTwoPageSpread ? _currentPage * 2 : _currentPage;
            final anchor = previous[index.clamp(0, previous.length - 1)];
            final logical = locateBookPage(_pages!, anchor);
            _currentPage = isTwoPageSpread ? logical ~/ 2 : logical;
          }
          _lastIsTwoPageSpread = isTwoPageSpread;
          _currentPage = _currentPage.clamp(0, flipCount - 1);
          final first = (isTwoPageSpread ? _currentPage * 2 : _currentPage) + 1;
          final logicalPageLabel = isTwoPageSpread && first < _pages!.length ? '$first-${first + 1}' : '$first';

          return BookReaderView(
            scaffoldKey: _scaffoldKey,
            flipKey: _flipKey,
            endDrawer: _tocDrawer(scrollProject, isTwoPageSpread),
            appBar: scrollProject == null ? null : _studioBar(scrollProject, 'Page $logicalPageLabel of ${_pages!.length}'),
            pages: _pages!,
            isTwoPageSpread: isTwoPageSpread,
            flipCount: flipCount,
            currentPage: _currentPage,
            pageLabel: logicalPageLabel,
            onPageFlipped: (pageNumber) => _onPageFlipped(pageNumber, isTwoPageSpread),
            onFlipStart: _playPageTurn,
          );
        },
      ),
    );
  }
}
