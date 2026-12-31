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
import 'package:front_porch_ai/ui/pages/story_reader/book_page_container.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';
import 'package:front_porch_ai/ui/theme/book_page_colors.dart';
import 'package:front_porch_ai/ui/theme/ink_colors.dart';
import 'package:front_porch_ai/ui/widgets/custom_page_flip.dart';

class BookReaderView extends StatelessWidget {
  final GlobalKey<ScaffoldState> scaffoldKey;
  final GlobalKey<CustomPageFlipState> flipKey;
  final PreferredSizeWidget? appBar;
  final Widget endDrawer;
  final List<BookPage> pages;
  final bool isTwoPageSpread;
  final int flipCount;
  final int currentPage;

  final String pageLabel;
  final ValueChanged<int> onPageFlipped;
  final VoidCallback onFlipStart;

  const BookReaderView({
    super.key,
    required this.scaffoldKey,
    required this.flipKey,
    required this.appBar,
    required this.endDrawer,
    required this.pages,
    required this.isTwoPageSpread,
    required this.flipCount,
    required this.currentPage,
    required this.pageLabel,
    required this.onPageFlipped,
    required this.onFlipStart,
  });

  @override
  Widget build(BuildContext context) {
    final book = BookPageColors.of(context);
    final accent = StudioColors.amberOf(context);
    final maxWidth = isTwoPageSpread ? 1160.0 : 580.0;
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: StudioColors.sideOf(context),
      endDrawer: endDrawer,
      appBar: appBar,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Container(
                  constraints: BoxConstraints(maxWidth: maxWidth + 16),
                  margin: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    gradient: LinearGradient(colors: [book.cover, StudioColors.bgOf(context), book.cover]),
                    boxShadow: [BoxShadow(color: InkColors.dim(.36), blurRadius: 24, offset: const Offset(0, 10))],
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: [for (int i = 5; i > 0; i--) BoxShadow(color: i.isOdd ? book.paperInner : book.paper, offset: Offset(0, i.toDouble()))],
                    ),
                    child: CustomPageFlip(
                      key: flipKey,
                      initialPage: currentPage,
                      count: flipCount,
                      spread: isTwoPageSpread,
                      onPageFlipped: onPageFlipped,
                      onFlipStart: onFlipStart,
                      leaf: (context, i) => BookPageContainer(
                        page: i < pages.length ? pages[i] : null,
                        number: i + 1,
                        isLeftSpread: isTwoPageSpread && i.isEven,
                        isRightSpread: isTwoPageSpread && i.isOdd,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: LinearProgressIndicator(
                value: flipCount > 1 ? currentPage / (flipCount - 1) : 1,
                backgroundColor: StudioColors.raiseOf(context),
                color: accent,
                minHeight: 2,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous page',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: currentPage > 0 ? () => flipKey.currentState?.previousPage() : null,
                ),
                Text(
                  'Page $pageLabel / ${pages.length}',
                  style: TextStyle(color: StudioColors.inkOf(context), fontFamily: 'Literata', fontSize: 13),
                ),
                IconButton(
                  tooltip: 'Next page',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: currentPage + 1 < flipCount ? () => flipKey.currentState?.nextPage() : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
