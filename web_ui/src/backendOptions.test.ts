// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { BACKEND_OPTIONS, backendOptionId } from './backendOptions';

const REPO_ROOT = join(__dirname, '..', '..');

describe('BACKEND_OPTIONS and TrustedRouter parity', () => {
  it('places TrustedRouter directly after OpenRouter with its API base URL', () => {
    const ids = BACKEND_OPTIONS.map((o) => o.id);
    const orIndex = ids.indexOf('openrouter');
    const trIndex = ids.indexOf('trustedrouter');
    expect(orIndex).toBeGreaterThanOrEqual(0);
    expect(trIndex).toBe(orIndex + 1);
    expect(BACKEND_OPTIONS[trIndex]).toEqual({
      id: 'trustedrouter',
      label: 'TrustedRouter',
      backend: 'openRouter',
      url: 'https://api.trustedrouter.com/v1',
      kind: 'api',
    });
  });

  it('resolves TrustedRouter URLs across case and trailing slash and rejects lookalikes', () => {
    expect(backendOptionId('openRouter', 'https://api.trustedrouter.com/v1')).toBe('trustedrouter');
    expect(backendOptionId('openRouter', 'HTTPS://API.TRUSTEDROUTER.COM/v1/')).toBe('trustedrouter');
    expect(backendOptionId('openRouter', 'https://api.trustedrouter.com.evil.com/v1')).toBe('custom');
    expect(backendOptionId('kobold', 'https://api.trustedrouter.com/v1')).toBe('kobold');
    expect(backendOptionId('omlx', 'https://api.trustedrouter.com/v1')).toBe('omlx');
  });

  it('matches the desktop RemoteProviderKind order, labels, and URLs', () => {
    const providerDart = readFileSync(
      join(REPO_ROOT, 'lib', 'services', 'storage', 'settings', 'remote_provider.dart'),
      'utf8',
    );
    const vaultDart = readFileSync(
      join(REPO_ROOT, 'lib', 'services', 'storage', 'settings', 'remote_api_key_vault.dart'),
      'utf8',
    );

    const enumMatch = /enum RemoteProviderKind\s*\{([^}]+)\}/.exec(providerDart);
    expect(enumMatch).not.toBeNull();
    const kinds = enumMatch![1]
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);

    const constants = new Map<string, string>();
    for (const m of vaultDart.matchAll(/const (k\w+ApiV1)\s*=\s*'([^']+)'/g)) {
      constants.set(m[1], m[2]);
    }

    const labels = new Map<string, string>();
    for (const m of providerDart.matchAll(/RemoteProviderKind\.(\w+)\s*=>\s*'([^']+)'/g)) {
      labels.set(m[1], m[2]);
    }

    const urls = new Map<string, string>();
    for (const m of providerDart.matchAll(/RemoteProviderKind\.(\w+)\s*=>\s*(k\w+ApiV1)/g)) {
      urls.set(m[1], constants.get(m[2]) ?? '');
    }

    expect(BACKEND_OPTIONS).toHaveLength(kinds.length);
    for (let i = 0; i < kinds.length; i++) {
      const kind = kinds[i];
      const opt = BACKEND_OPTIONS[i];
      expect(opt.label).toBe(labels.get(kind));
      expect(opt.url ?? '').toBe(urls.get(kind) ?? '');
    }
  });
});
