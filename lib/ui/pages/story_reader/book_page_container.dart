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
import 'package:front_porch_ai/ui/pages/story_reader/book_page_content.dart';
import 'package:front_porch_ai/ui/theme/book_page_colors.dart';

import 'package:front_porch_ai/ui/theme/ink_colors.dart';

class BookPageContainer extends StatelessWidget {
  final BookPage? page;
  final int number;
  final bool isLeftSpread;
  final bool isRightSpread;

  const BookPageContainer({super.key, required this.page, required this.number, this.isLeftSpread = false, this.isRightSpread = false});

  @override
  Widget build(BuildContext context) {
    final page = this.page;
    final book = BookPageColors.of(context);
    if (page == null) {
      return Container(
        decoration: BoxDecoration(
          color: book.paperInner,
          borderRadius: BorderRadius.horizontal(left: Radius.circular(isRightSpread ? 0 : 4), right: Radius.circular(isLeftSpread ? 0 : 4)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: isLeftSpread
              ? [book.paperEdge, book.paper, book.paper, book.paperInner, book.cover]
              : isRightSpread
              ? [book.cover, book.paperInner, book.paper, book.paper, book.paperEdge]
              : [book.paperEdge, book.paper, book.paperEdge],
          stops: isLeftSpread
              ? const [0, .1, .9, .96, 1]
              : isRightSpread
              ? const [0, .04, .1, .9, 1]
              : const [0, .5, 1],
        ),
        borderRadius: BorderRadius.horizontal(left: Radius.circular(isRightSpread ? 0 : 4), right: Radius.circular(isLeftSpread ? 0 : 4)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(isRightSpread ? 0 : 4), right: Radius.circular(isLeftSpread ? 0 : 4)),
        child: Stack(
          children: [
            if (isLeftSpread)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 40,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [InkColors.dim(.42), Colors.transparent]),
                  ),
                ),
              ),
            if (isRightSpread)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 40,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [InkColors.dim(.42), Colors.transparent]),
                  ),
                ),
              ),

            if (!isLeftSpread && !isRightSpread)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 24,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [book.edgeShade, Colors.transparent]),
                  ),
                ),
              ),

            Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Text(
                '—  $number  —',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Literata', fontSize: 12, color: book.inkMuted),
              ),
            ),
            Container(
              alignment: page.type == BookPageType.prose ? Alignment.topLeft : Alignment.center,
              padding: EdgeInsets.fromLTRB(
                isRightSpread ? 40 : 32, // More padding near binding
                48,
                isLeftSpread ? 40 : 32,
                48,
              ),
              child: SingleChildScrollView(primary: false, child: BookPageContent(page: page)),
            ),
          ],
        ),
      ),
    );
  }
}
