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
import 'package:front_porch_ai/ui/pages/story_reader/book_page.dart';

import 'story_read_along.dart';

import 'package:front_porch_ai/ui/theme/book_page_colors.dart';

class BookPageContent extends StatelessWidget {
  final BookPage page;

  const BookPageContent({super.key, required this.page});

  @override
  Widget build(BuildContext context) {
    final book = BookPageColors.of(context);
    switch (page.type) {
      case BookPageType.title:
        return _titlePage(page, book);
      case BookPageType.actTitle:
        return _actTitlePage(page, book);
      case BookPageType.prose:
        return _prosePage(page, book);
      case BookPageType.end:
        return _endPage(page, book);
    }
  }

  Widget _titlePage(BookPage page, BookPageColors book) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('— ◆ —', style: TextStyle(color: book.inkWarm, fontSize: 20, letterSpacing: 8)),
        const SizedBox(height: 24),
        Text(
          page.title,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Literata', fontSize: 32, fontWeight: FontWeight.bold, color: book.inkStrong, height: 1.3),
        ),
        const SizedBox(height: 16),
        Container(width: 60, height: 1, color: book.inkWarm),
        const SizedBox(height: 16),
        Text(
          page.body,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Literata', fontSize: 14, fontStyle: FontStyle.italic, color: book.inkMuted, height: 1.6),
        ),
        const SizedBox(height: 32),
        Text('— ◆ —', style: TextStyle(color: book.inkWarm, fontSize: 20, letterSpacing: 8)),
        const SizedBox(height: 48),
        Text(
          'A Porch Story',
          style: TextStyle(fontFamily: 'Literata', fontSize: 12, color: book.inkFaint, letterSpacing: 3),
        ),
      ],
    );
  }

  Widget _actTitlePage(BookPage page, BookPageColors book) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: const Size(182, 90), painter: _ActPlate(book.inkWarm)),
        const SizedBox(height: 16),
        Text(
          page.title,
          style: TextStyle(fontFamily: 'Literata', fontSize: 16, letterSpacing: 4, color: book.inkWarm),
        ),
        const SizedBox(height: 16),
        Container(width: 40, height: 1, color: book.inkWarm),
        const SizedBox(height: 16),
        Text(
          page.subtitle ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Literata', fontSize: 26, fontWeight: FontWeight.bold, color: book.inkStrong, height: 1.3),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            page.body,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Literata', fontSize: 13, fontStyle: FontStyle.italic, color: book.inkMuted, height: 1.6),
          ),
        ),
      ],
    );
  }

  Widget _prosePage(BookPage page, BookPageColors book) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (page.title.isNotEmpty) ...[
          Text(page.title, style: kSceneTitleStyle.copyWith(color: book.inkStrong)),
          if (page.subtitle != null && page.subtitle!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(page.subtitle!, style: kSceneLocationStyle.copyWith(color: book.inkFaint)),
            ),
          const SizedBox(height: 4),
          Container(width: 40, height: 1, color: book.inkWarm),
          const SizedBox(height: 16),
        ],
        NarratedText(
          page.body,
          act: page.actIndex ?? -1,
          scene: page.sceneIndex ?? -1,
          offset: page.sceneOffset,
          style: kStoryProseStyle.copyWith(color: book.ink),
        ),
      ],
    );
  }

  Widget _endPage(BookPage page, BookPageColors book) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('— ◆ —', style: TextStyle(color: book.inkWarm, fontSize: 20, letterSpacing: 8)),
        const SizedBox(height: 32),
        Text(
          'The End',
          style: TextStyle(fontFamily: 'Literata', fontSize: 28, fontStyle: FontStyle.italic, color: book.inkStrong),
        ),
        const SizedBox(height: 16),
        Text(
          page.body,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Literata', fontSize: 14, color: book.inkFaint, letterSpacing: 2),
        ),
        const SizedBox(height: 48),
        Text('— ◆ —', style: TextStyle(color: book.inkWarm, fontSize: 20, letterSpacing: 8)),
      ],
    );
  }
}

/// A small engraved landscape, printed in the selected accent ink.
class _ActPlate extends CustomPainter {
  const _ActPlate(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 182, size.height / 90);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeJoin = StrokeJoin.round;
    void line(List<double> points) {
      final path = Path()..moveTo(points[0], points[1]);
      for (int i = 2; i < points.length; i += 2) {
        path.lineTo(points[i], points[i + 1]);
      }
      canvas.drawPath(path, pen);
    }

    canvas.drawArc(const Rect.fromLTWH(58, 5, 66, 66), 3.05, 3.33, false, pen);
    canvas.drawCircle(const Offset(98, 26), 8, pen);
    line([12, 63, 34, 56, 47, 49, 56, 51, 75, 32, 87, 44, 92, 43, 117, 62]);
    line([96, 45, 110, 35, 117, 41, 123, 39, 143, 55, 170, 63]);
    line([49, 61, 75, 32, 69, 47, 75, 44, 79, 51, 82, 46, 96, 61]);
    line([101, 49, 110, 35, 112, 46, 117, 44, 133, 61]);
    for (int i = 0; i < 6; i++) {
      line([56 + i * 4.0, 61, 66 + i * 3.0, 50 + i.toDouble()]);
      line([116 + i * 4.0, 61, 111 + i * 3.0, 53 - i * .5]);
    }
    for (final (x, y) in const [(24.0, 38.0), (36.0, 27.0), (45.0, 41.0), (139.0, 38.0), (150.0, 30.0), (158.0, 44.0)]) {
      line([x, y, x, 63]);
      for (int i = 0; i < 5; i++) {
        final h = y + (62 - y) * i / 5;
        line([x - i - 2, h + 6, x, h, x + i + 2, h + 6]);
      }
    }
    line([6, 64, 176, 64]);
    line([21, 68, 74, 68]);
    line([81, 68, 118, 68]);
    line([124, 68, 161, 68]);
    line([37, 72, 97, 72]);
    line([109, 72, 142, 72]);
    line([58, 76, 80, 76]);
    line([86, 76, 123, 76]);
    line([73, 80, 107, 80]);
    line([87, 84, 96, 84]);
  }

  @override
  bool shouldRepaint(_ActPlate oldDelegate) => oldDelegate.ink != ink;
}
