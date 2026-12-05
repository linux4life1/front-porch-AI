// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

bool isSafeOutboundUrl(Uri uri) {
  try {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    var host = uri.host.trim().toLowerCase();
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    if (host.isEmpty) return false;
    if (host == 'localhost' || host.endsWith('.localhost')) return false;
    if (host.endsWith('.local')) return false;

    final addr = InternetAddress.tryParse(host);
    if (addr != null) {
      if (addr.isLoopback || addr.isLinkLocal) return false;
      if (addr.type == InternetAddressType.IPv4) {
        return !_isBlockedIpv4(addr.rawAddress);
      }
      if (addr.type == InternetAddressType.IPv6) {
        return !_isBlockedIpv6(addr.rawAddress);
      }
      return false;
    }

    final labels = host.split('.');
    if (RegExp(r'^(0x[0-9a-f]+|\d+)$').hasMatch(labels.last)) return false;
    if (_spellsBlockedIpv4(labels)) return false;
    return true;
  } catch (_) {
    return false;
  }
}

bool _spellsBlockedIpv4(List<String> labels) {
  final candidates = <String>[
    if (labels.length >= 4) labels.take(4).join('.'),
    if (labels.isNotEmpty && labels.first.contains('-')) labels.first.replaceAll('-', '.'),
  ];
  for (final c in candidates) {
    final a = InternetAddress.tryParse(c);
    if (a == null || a.type != InternetAddressType.IPv4) continue;
    if (a.isLoopback || a.isLinkLocal || _isBlockedIpv4(a.rawAddress)) {
      return true;
    }
  }
  return false;
}

bool _isBlockedIpv4(List<int> b) {
  if (b.length != 4) return true;
  final a = b[0], c = b[1];
  if (a == 0 || a == 10 || a == 127) return true;
  if (a == 169 && c == 254) return true;
  if (a == 172 && c >= 16 && c <= 31) return true;
  if (a == 192 && c == 168) return true;
  if (a == 100 && c >= 64 && c <= 127) return true;
  if (a == 192 && c == 0 && b[2] == 0) return true;
  if (a == 198 && (c == 18 || c == 19)) return true;
  if (a >= 224) return true;
  return false;
}

bool _isBlockedIpv6(List<int> b) {
  if (b.length != 16) return true;
  if ((b[0] & 0xfe) == 0xfc) return true;
  var mapped = true;
  for (var i = 0; i < 10; i++) {
    if (b[i] != 0) {
      mapped = false;
      break;
    }
  }
  if (mapped && b[10] == 0xff && b[11] == 0xff) {
    return _isBlockedIpv4(b.sublist(12));
  }
  return false;
}
