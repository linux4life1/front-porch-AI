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

bool continueNeedsJoiningSpace(String text) =>
    text.isNotEmpty && text.trimRight() == text;

String padContinuePartial(String partial) =>
    continueNeedsJoiningSpace(partial) ? '$partial ' : partial;

bool startsWithContinuationPunctuation(String text) =>
    text.isNotEmpty && ',.:;!?。！？、，；：”’»」』】）)]}…'.contains(text[0]);

bool endsWithUnspacedSentence(String text) =>
    text.isNotEmpty && '。！？'.contains(text[text.length - 1]);

String glueContinueText(
  String prefix,
  String newPart, {
  bool attachLeadingPunctuation = false,
}) {
  final right = newPart.trimLeft();
  if (prefix.isEmpty) return right.trimRight();
  if (right.isEmpty) return prefix.trimRight();
  final attached =
      attachLeadingPunctuation &&
      (startsWithContinuationPunctuation(right) ||
          (newPart == right && endsWithUnspacedSentence(prefix)));
  final needsSpace = continueNeedsJoiningSpace(prefix) && !attached;
  final joined = needsSpace ? '$prefix $right' : '$prefix$right';
  return joined.trimRight();
}
