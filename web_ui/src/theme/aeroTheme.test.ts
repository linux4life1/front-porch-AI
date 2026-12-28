// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import { beforeEach, describe, expect, it } from 'vitest';
import { applyChatColors, DEFAULT_CHAT_COLORS } from '../chatColors';
import { applyCachedTheme, applyTheme, loadThemeWire, parseThemeWire, receiveThemeWire, saveThemeChoice } from './appTheme';
const wire = {
  mode: 'dark' as const,
  chrome: 'aero' as const,
  dark: { 'aero-card': 'linear-gradient(to bottom, #235579, #09182d)', surface: '#142c46', 'chat-user-text': '#f5fbff', 'chat-ai-text': '#f7fbff' },
  light: { 'aero-card': 'linear-gradient(to bottom, #ffffff, #dfeaf9)', surface: '#e3eff9', 'chat-user-text': '#102c47', 'chat-ai-text': '#102c47' },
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
  it('uses the mode wire for unpicked message ink and preserves explicit overrides', () => {
    receiveThemeWire(wire);
    saveThemeChoice('light');
    const defaults = { ...DEFAULT_CHAT_COLORS, userText: '#102c47', aiText: '#102c47' };
    applyChatColors(defaults, defaults);
    expect(document.documentElement.style.getPropertyValue('--chat-user-text')).toBe('');
    expect(document.getElementById('fpai-theme')?.textContent).toContain('--chat-user-text: #102c47');
    applyChatColors({ ...defaults, userText: '#123456' }, defaults);
    expect(document.documentElement.style.getPropertyValue('--chat-user-text')).toBe('#123456');
    applyChatColors(defaults, defaults);
    expect(document.documentElement.style.getPropertyValue('--chat-user-text')).toBe('');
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
