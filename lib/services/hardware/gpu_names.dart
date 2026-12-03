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

bool gpuNamesMatch(String a, String b) {
  final tokensA = _gpuNameTokens(a);
  final tokensB = _gpuNameTokens(b);
  if (tokensA.isEmpty || tokensB.isEmpty) return false;
  final smaller = tokensA.length <= tokensB.length ? tokensA : tokensB;
  final larger = identical(smaller, tokensA) ? tokensB : tokensA;
  if (smaller.length < 2) return false;
  return smaller.every(larger.contains);
}

Set<String> _gpuNameTokens(String name) =>
    name.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((t) => t.isNotEmpty && t != 'tm' && t != 'r').toSet();

String vendorFromGpuName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('nvidia') ||
      lower.contains('geforce') ||
      lower.contains('quadro') ||
      lower.contains('rtx ') ||
      lower.contains('gtx ') ||
      lower.contains('tesla ')) {
    return 'Nvidia';
  }
  if (lower.contains('amd') ||
      lower.contains('radeon') ||
      lower.contains('ati ') ||
      lower.contains('firepro') ||
      lower.contains('instinct')) {
    return 'AMD';
  }
  if (lower.contains('intel') || lower.contains('iris') || lower.contains('uhd') || lower.contains('arc ')) {
    return 'Intel';
  }
  return 'Unknown';
}
