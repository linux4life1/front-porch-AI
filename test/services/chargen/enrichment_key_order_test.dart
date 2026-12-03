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

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen_service.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/llm_service.dart';

const _description =
    'Tall, with calloused hands and a crooked smile, always in the same worn '
    'leather jacket she refuses to replace no matter the season.';
const _scenario =
    'The bar is closing and {{char}} has locked the door with {{user}} still '
    'inside, a bottle of the good stuff already on the counter between them.';
const _personality =
    'Sharp-tongued but secretly soft; she deflects sincerity with bar jokes '
    'and only drops the act around people who have earned it over months.';

class _OutOfOrderLlm extends LLMService {
  @override
  Stream<String> generateStream(GenerationParams params) async* {
    if (params.prompt.contains('rewrite these three fields')) {
      yield '{\n'
          '  "description": "$_description",\n'
          '  "scenario": "$_scenario",\n'
          '  "personality": "$_personality"\n'
          '}';
      return;
    }
    yield 'I talk like the bar taught me: fast, warm, and armored.';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'out-of-order-test';
}

void main() {
  test('out-of-order enrichment keys do not swallow each other', () async {
    final gen = CharacterGenService(_OutOfOrderLlm());
    final result = await gen.enhanceCharacter(
      source: CharacterCard(
        name: 'Nina',
        description: 'Original description of Nina.',
        personality: 'Original personality of Nina.',
        scenario: 'Original scenario: a quiet bar after hours, {{user}} walks in.',
        firstMessage: 'Original first message.',
      ),
      selection: const EnhanceSelection(description: true, personality: true, scenario: true, exampleDialogue: false),
      chatGrounding: 'User: hey Nina\nNina: well, look who wandered in',
    );

    expect(result, isNotNull);
    expect(
      result!.description,
      isNot(contains('"scenario"')),
      reason:
          'THE BUG: description ran to the far "personality" key and dragged '
          'the entire scenario field — raw JSON punctuation and all — with it',
    );
    expect(result.description, isNot(contains('locked the door')));
    expect(result.description.replaceAll('{{char}}', 'Nina'), _description.replaceAll('{{char}}', 'Nina'));
    expect(result.personality.replaceAll('{{char}}', 'Nina'), _personality.replaceAll('{{char}}', 'Nina'));
    expect(result.scenario, isNot(contains('"personality"')));
    expect(result.scenario, contains('locked the door'));
  });
}
