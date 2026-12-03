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

import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/tool_choice_style_probe.dart';

Object toolChoiceValue({String? functionName}) {
  if (functionName == null || functionName.isEmpty) return 'auto';
  return {
    'type': 'function',
    'function': {'name': functionName},
  };
}

Object _styleValue(ToolChoiceStyle style, {String? functionName}) {
  switch (style) {
    case ToolChoiceStyle.named:
      return toolChoiceValue(functionName: functionName);
    case ToolChoiceStyle.required:
      return kToolChoiceRequired;
    case ToolChoiceStyle.auto:
      return 'auto';
  }
}

Map<String, dynamic> attachTools(
  Map<String, dynamic> payload, {
  required List<Map<String, dynamic>> tools,
  String? toolChoice,
  bool stream = false,
  ToolChoiceStyle style = ToolChoiceStyle.named,
  bool includeUsage = false,
}) {
  payload['stream'] = stream;
  if (tools.isEmpty) {
    payload.remove('tools');
    payload.remove('tool_choice');
  } else {
    payload['tools'] = tools;
    payload['tool_choice'] = _styleValue(style, functionName: toolChoice);
  }
  if (stream && includeUsage) {
    payload['stream_options'] = {'include_usage': true};
  }
  return payload;
}

final _toolChoiceBody = RegExp(r'tool[_ ]?choice', caseSensitive: false);

bool isToolChoiceStyleRejection(int statusCode, String body) => statusCode == 400 && _toolChoiceBody.hasMatch(body);

Future<http.Response> attachToolsWithStyleRetry({
  required String identity,
  required List<Map<String, dynamic>> tools,
  String? toolChoice,
  required Map<String, dynamic> basePayload,
  required Future<http.Response> Function(Map<String, dynamic> payload) post,
  ToolChoiceStyleProbe? probe,
  bool stream = false,
}) async {
  final styleProbe = probe ?? ToolChoiceStyleProbe.instance;
  var style = styleProbe.startingStyleFor(identity, toolChoice: toolChoice);

  Future<http.Response> once(ToolChoiceStyle s) {
    final payload = Map<String, dynamic>.from(basePayload);
    attachTools(payload, tools: tools, toolChoice: toolChoice, stream: stream, style: s);
    return post(payload);
  }

  var response = await once(style);
  if (toolChoice == null || toolChoice.isEmpty) return response;
  if (!isToolChoiceStyleRejection(response.statusCode, response.body)) {
    return response;
  }

  if (style == ToolChoiceStyle.named) {
    styleProbe.remember(identity, ToolChoiceStyle.required);
    response = await once(ToolChoiceStyle.required);
    if (!isToolChoiceStyleRejection(response.statusCode, response.body)) {
      return response;
    }
    style = ToolChoiceStyle.required;
  }
  if (style == ToolChoiceStyle.required) {
    return once(ToolChoiceStyle.auto);
  }
  return response;
}
