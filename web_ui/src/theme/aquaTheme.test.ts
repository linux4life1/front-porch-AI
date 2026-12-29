// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import { beforeEach, describe, expect, it } from 'vitest';
import { applyCachedTheme, applyTheme, loadThemeWire, parseThemeWire, receiveThemeWire, saveThemeChoice } from './appTheme';

const wire = {
  mode: 'dark' as const,
  chrome: 'aqua' as const,
  dark: { 'aqua-card': 'linear-gradient(to bottom, #303c4d, #313e50)', 'aqua-stripes': 'repeating-linear-gradient(to bottom, #445566 0px, transparent 1px, transparent 4px)', 'chat-user-text': '#f5fbff', surface: '#303c4d' },
  light: { 'aqua-card': 'linear-gradient(to bottom, #ffffff, #dde3ea)', 'aqua-stripes': 'repeating-linear-gradient(to bottom, #aabbcc 0px, transparent 1px, transparent 4px)', 'chat-user-text': '#172c42', surface: '#e4e8ed' },
};

describe('Aqua theme mode and chrome', () => {
  beforeEach(() => {
    localStorage.clear();
    applyTheme(null, 'desktop');
  });
  it('persists explicit Aqua and uses native tokens for the local mode', () => {
    expect(receiveThemeWire(wire)).toEqual(wire);
    expect(document.documentElement.dataset.themeChrome).toBe('aqua');
    expect(document.getElementById('fpai-theme')?.textContent).toContain(wire.dark['aqua-stripes']);
    expect(saveThemeChoice('light')).toBe('light');
    expect(loadThemeWire()).toEqual(wire);
    expect(applyCachedTheme()).toBe('light');
    expect(document.getElementById('fpai-theme')?.textContent).toContain('--chat-user-text: #172c42');
  });
  it('switches from Aqua to Aero and flat without retaining Aqua tokens', () => {
    receiveThemeWire(wire);
    const aero = { ...wire, chrome: 'aero' as const, dark: { surface: '#142c46' }, light: { surface: '#e3eff9' } };
    expect(receiveThemeWire(aero)).toEqual(aero);
    expect(document.documentElement.dataset.themeChrome).toBe('aero');
    expect(document.getElementById('fpai-theme')?.textContent).not.toContain('aqua-stripes');
    const flat = { mode: 'light' as const, dark: { surface: '#212121' }, light: { surface: '#efefef' } };
    expect(parseThemeWire({ ...flat, chrome: 'unknown' })).toEqual(flat);
    receiveThemeWire(flat);
    expect(document.documentElement.dataset.themeChrome).toBeUndefined();
  });
});
