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

library;

String _stripThinkParts(String text) {
  var out = text.replaceAll(RegExp(r'<\/?think>.*?<\/think>', dotAll: true, caseSensitive: false), '');
  final lastOpen = out.toLowerCase().lastIndexOf('<think>');
  if (lastOpen != -1) out = out.substring(0, lastOpen);
  return out.replaceAll(RegExp(r'<\/?think[^>]*>', caseSensitive: false), '');
}

String _squeeze(String text) => text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

String _dropCardImportLine(String text) =>
    text.replaceAll(RegExp(r'Auto-imported from character card:.*?(?:\n|$)', caseSensitive: false), '');

String stripThinkForVisual(String text) {
  if (text.isEmpty) return text;
  return _squeeze(_stripThinkParts(text));
}

String cleanVisualSourceText(String text) {
  if (text.isEmpty) return text;
  return _squeeze(_dropCardImportLine(_stripThinkParts(text)));
}
