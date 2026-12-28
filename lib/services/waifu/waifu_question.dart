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

class WaifuQuestionRequest {
  const WaifuQuestionRequest({required this.prompt, this.choices = const [], this.multiple = false, this.custom = true});

  factory WaifuQuestionRequest.fromOpenCode(Map<String, dynamic> question) {
    final options = question['options'];
    final choices = <String>[];
    final descriptions = <String>[];
    if (options is List) {
      for (final option in options.whereType<Map>()) {
        final label = option['label']?.toString() ?? '';
        if (label.isEmpty) continue;
        choices.add(label);
        final detail = option['description']?.toString() ?? '';
        if (detail.isNotEmpty) descriptions.add('$label — $detail');
      }
    }
    return WaifuQuestionRequest(
      prompt: [question['question'], ...descriptions].join('\n'),
      choices: choices,
      multiple: question['multiple'] == true,
      custom: question['custom'] != false,
    );
  }

  final bool multiple;
  final bool custom;
  final String prompt;
  final List<String> choices;
}

typedef WaifuQuestionFn = Future<List<String>> Function(WaifuQuestionRequest request);
