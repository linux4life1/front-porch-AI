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
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/ui/pages/story_reader/book_page.dart';

List<BookPage> paginateStory({
  required StoryProject? project,
  required BoxConstraints constraints,
  required bool isTwoPageSpread,
  required EdgeInsets viewPadding,
  TextScaler scaler = TextScaler.noScaling,
}) {
  if (project == null) {
    return [BookPage(type: BookPageType.title, title: 'Story Not Found', body: '')];
  }

  final width = constraints.maxWidth - viewPadding.horizontal - 48;
  final availableWidth = ((isTwoPageSpread ? width / 2 : width).clamp(1.0, 580.0) - (isTwoPageSpread ? 72 : 64)).clamp(1.0, 580.0);
  // Bar, binding and its margins, pager, then the page's inset.
  final availableHeight = (constraints.maxHeight - viewPadding.vertical - 48 - 44 - 50 - 96).clamp(112.0, double.infinity);

  final List<BookPage> newPages = [];

  newPages.add(BookPage(type: BookPageType.title, title: project.title, body: project.concept));

  double measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: availableWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  for (int actIdx = 0; actIdx < project.acts.length; actIdx++) {
    final act = project.acts[actIdx];
    final scenes = project.scenes[actIdx] ?? [];

    newPages.add(BookPage(type: BookPageType.actTitle, actIndex: actIdx, title: 'Act ${act.number}', subtitle: act.title, body: act.description));

    for (int sceneIdx = 0; sceneIdx < scenes.length; sceneIdx++) {
      final scene = scenes[sceneIdx];
      final fullProse = StoryNarrationService.sceneText(project, actIdx, sceneIdx);
      if (fullProse.isEmpty) continue;

      final headerHeight = scene.title.isEmpty
          ? 0.0
          : 21 + measure(scene.title, kSceneTitleStyle) + (scene.location.isEmpty ? 0 : 4 + measure(scene.location, kSceneLocationStyle));
      // Lay out each scene once. Use the engine's line boundaries so a page
      // break cannot split a surrogate pair or drop a word in unspaced prose.
      final painter = TextPainter(
        text: TextSpan(text: fullProse, style: kStoryProseStyle),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: availableWidth);
      try {
        final lines = painter.computeLineMetrics();
        int start = 0;
        bool opening = true;
        double used = headerHeight;
        for (int i = 0; i < lines.length; i++) {
          used += lines[i].height;
          final last = i == lines.length - 1;
          if (!last && used + lines[i + 1].height <= availableHeight) continue;
          final end = last
              ? fullProse.length
              : painter.getLineBoundary(painter.getPositionForOffset(Offset(0, lines[i + 1].baseline - lines[i + 1].ascent / 2))).start;
          if (end <= start) continue;
          final body = fullProse.substring(start, end).trim();
          if (body.isNotEmpty) {
            newPages.add(
              BookPage(
                type: BookPageType.prose,
                title: opening ? scene.title : '',
                subtitle: opening ? scene.location : '',
                body: body,
                actIndex: actIdx,
                sceneIndex: sceneIdx,
                sceneOffset: start + fullProse.substring(start, end).length - fullProse.substring(start, end).trimLeft().length,
              ),
            );
            opening = false;
          }
          start = end;
          used = 0;
        }
      } finally {
        painter.dispose();
      }
    }
  }

  newPages.add(BookPage(type: BookPageType.end, title: 'The End', body: '— ${project.title} —'));

  return newPages;
}

/// Restore the same passage when the sidebar, type scale or window changes.
int locateBookPage(List<BookPage> pages, BookPage anchor) {
  return pages.lastIndexWhere(
    (p) => p.type == anchor.type && p.actIndex == anchor.actIndex && p.sceneIndex == anchor.sceneIndex && p.sceneOffset <= anchor.sceneOffset,
  );
}

int flipPageCountFor(List<BookPage> pages, double screenWidth) {
  if (screenWidth > 800) {
    return (pages.length / 2).ceil();
  }
  return pages.length;
}
