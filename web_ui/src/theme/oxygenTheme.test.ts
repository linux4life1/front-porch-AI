// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import { beforeEach, describe, expect, it } from 'vitest';
import { applyCachedTheme, applyTheme, loadThemeWire, parseThemeWire, receiveThemeWire, saveThemeChoice } from './appTheme';

const wire = {
  mode: 'dark' as const,
  chrome: 'oxygen' as const,
  dark: { 'oxygen-card': 'linear-gradient(to bottom, #303c4d, #313e50)', 'oxygen-selection': 'linear-gradient(to bottom, #445566, #303c4d)', 'chat-user-text': '#f5fbff', surface: '#303c4d' },
  light: { 'oxygen-card': 'linear-gradient(to bottom, #ffffff, #dde3ea)', 'oxygen-selection': 'linear-gradient(to bottom, #dce8ef, #e4e8ed)', 'chat-user-text': '#172c42', surface: '#e4e8ed' },
};

describe('Oxygen theme mode and chrome', () => {
  beforeEach(() => {
    localStorage.clear();
    applyTheme(null, 'desktop');
  });
  it('persists explicit Oxygen and uses native tokens for the local mode', () => {
    expect(receiveThemeWire(wire)).toEqual(wire);
    expect(document.documentElement.dataset.themeChrome).toBe('oxygen');
    expect(document.getElementById('fpai-theme')?.textContent).toContain(wire.dark['oxygen-selection']);
    expect(saveThemeChoice('light')).toBe('light');
    expect(loadThemeWire()).toEqual(wire);
    expect(applyCachedTheme()).toBe('light');
    expect(document.getElementById('fpai-theme')?.textContent).toContain('--chat-user-text: #172c42');
  });
  it('switches from Oxygen to Aero and flat without retaining Oxygen tokens', () => {
    receiveThemeWire(wire);
    const aero = { ...wire, chrome: 'aero' as const, dark: { surface: '#142c46' }, light: { surface: '#e3eff9' } };
    expect(receiveThemeWire(aero)).toEqual(aero);
    expect(document.documentElement.dataset.themeChrome).toBe('aero');
    expect(document.getElementById('fpai-theme')?.textContent).not.toContain('oxygen-selection');
    const flat = { mode: 'light' as const, dark: { surface: '#212121' }, light: { surface: '#efefef' } };
    expect(parseThemeWire({ ...flat, chrome: 'unknown' })).toEqual(flat);
    receiveThemeWire(flat);
    expect(document.documentElement.dataset.themeChrome).toBeUndefined();
  });
});
