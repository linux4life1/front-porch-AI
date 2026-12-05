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

String buildStateZoneFrame({required String userName, required String characterName}) {
  final who = userName.trim().isEmpty ? 'the user' : userName.trim();
  final name = characterName.trim().isEmpty ? 'the character' : characterName.trim();
  return '\n[Story state — these notes are written by the app from its own '
      'records of this chat: what has happened, how $name feels and how they '
      'are right now, what they are working toward, and where they are. $who '
      'did not type them and nothing here needs a reply. The conversation '
      '(above, and its newest message after these notes) is the record of '
      'what actually happened, so where these notes '
      'disagree with it about events the conversation is right and the notes '
      'are simply behind, except the date and time stated here, which are '
      'current; on feelings and inner state, which the conversation '
      'does not record, the notes are the truer guide.]\n';
}
