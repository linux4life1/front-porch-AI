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

const kWaifuCompactAt = 0.75;
const kWaifuDefaultContextTokens = 8192;
const kWaifuCompactPrefix = '[Session compact]';

int waifuEstimateTokens(String text) {
  if (text.isEmpty) return 0;
  return (text.length / 4).ceil();
}

const kWaifuOpenCodeNativeToolTokens = 2800;

const kWaifuMcpToolSchemaTokens = 160;

int waifuOpenCodePromptEstimate({required String systemPrompt, required String speech, int mcpToolCount = 0}) {
  final mcp = mcpToolCount < 0 ? 0 : mcpToolCount;
  return waifuEstimateTokens(systemPrompt) +
      waifuEstimateTokens(speech) +
      kWaifuOpenCodeNativeToolTokens +
      mcp * kWaifuMcpToolSchemaTokens;
}

bool waifuLooksLikeOmlxUrl(String url) {
  final u = url.toLowerCase();
  return u.contains('localhost:8000') || u.contains('127.0.0.1:8000');
}

int waifuResolveContextBudget({required int porchContextSize, required String? apiUrl}) {
  final porch = porchContextSize < 1 ? kWaifuDefaultContextTokens : porchContextSize;
  if (apiUrl != null && waifuLooksLikeOmlxUrl(apiUrl) && porch > 65536) {
    return 40960;
  }
  return porch;
}

int waifuFillUsed({required int tokensUsed, required bool fromApi, required int estimated}) =>
    fromApi && tokensUsed > 0 ? tokensUsed : estimated;
