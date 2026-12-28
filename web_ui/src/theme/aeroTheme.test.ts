// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import { beforeEach, describe, expect, it } from 'vitest';
import { applyCachedTheme, applyTheme, loadThemeWire, parseThemeWire, receiveThemeWire, saveThemeChoice } from './appTheme';
const wire = {
  mode: 'dark' as const,
  chrome: 'aero' as const,
  dark: { 'aero-card': 'linear-gradient(to bottom, #235579, #09182d)', surface: '#142c46' },
  light: { 'aero-card': 'linear-gradient(to bottom, #ffffff, #dfeaf9)', surface: '#e3eff9' },
};
describe('Aero theme wire', () => {
  beforeEach(() => {
    localStorage.clear();
    applyTheme(null, 'desktop');
  });
  it('persists optional chrome and paints the device mode without inventing colours', () => {
    expect(receiveThemeWire(wire)).toEqual(wire);
    expect(document.documentElement.dataset.themeChrome).toBe('aero');
    expect(document.getElementById('fpai-theme')?.textContent).toContain(wire.dark['aero-card']);
    expect(saveThemeChoice('light')).toBe('light');
    expect(loadThemeWire()).toEqual(wire);
    expect(applyCachedTheme()).toBe('light');
    expect(document.getElementById('fpai-theme')?.textContent).toContain(wire.light['aero-card']);
  });
  it('clears chrome when switched back to a flat legacy theme', () => {
    receiveThemeWire(wire);
    const flat = { mode: 'light' as const, dark: { surface: '#212121' }, light: { surface: '#efefef' } };
    expect(parseThemeWire({ ...flat, chrome: 'unknown' })).toEqual(flat);
    expect(receiveThemeWire(flat)).toEqual(flat);
    expect(document.documentElement.dataset.themeChrome).toBeUndefined();
    expect(document.getElementById('fpai-theme')?.textContent).not.toContain('aero-card');
  });
});
