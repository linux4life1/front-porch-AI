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

import 'package:front_porch_ai/services/llm_service.dart';

const String kOmlxApiUrl = 'http://localhost:8000/v1';

bool isOmlxApiUrl(String apiUrl) {
  final u = apiUrl.trim();
  return (u.endsWith('/') ? u.substring(0, u.length - 1) : u) == kOmlxApiUrl;
}

const int kOmlxNoRepeatNgramMin = 12;
const int kOmlxNoRepeatNgramMax = 32;

Map<String, Object> omlxSamplerFields(GenerationParams params) => {
  if (params.xtcProbability > 0) ...{'xtc_probability': params.xtcProbability, 'xtc_threshold': params.xtcThreshold},
  if (params.repPenTokens > 0) 'repetition_context_size': params.repPenTokens,
  if (params.dryMultiplier > 0) 'no_repeat_ngram_size': omlxNoRepeatNgramSize(params.dryMultiplier),
};

int omlxNoRepeatNgramSize(double dryMultiplier) =>
    (16 / dryMultiplier).clamp(kOmlxNoRepeatNgramMin.toDouble(), kOmlxNoRepeatNgramMax.toDouble()).round();
