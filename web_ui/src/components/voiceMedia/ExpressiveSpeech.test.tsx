// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { ExpressiveSpeech } from './ExpressiveSpeech';
import type { VoiceMediaStatus } from './useVoiceMediaWire';

let root: Root;
let panel: HTMLDivElement;
const write = vi.fn();

beforeEach(() => {
  vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);
  write.mockClear();
  panel = document.createElement('div');
  document.body.append(panel);
  root = createRoot(panel);
});

afterEach(() => {
  act(() => root.unmount());
  panel.remove();
  vi.unstubAllGlobals();
});

function render(values: Partial<VoiceMediaStatus> = {}) {
  const status: VoiceMediaStatus = {
    ttsEnabled: true, sttAvailable: false, expressionEngine: 'zonos3',
    expressionReady: true, speechMode: 'off', ...values,
  };
  act(() => root.render(<ExpressiveSpeech status={status} write={write} />));
}

test('delivery modes and keyboard intensity commit one edit at a time', () => {
  render();
  const mode = panel.querySelector('select')!;
  expect(Array.from(mode.options, o => o.text)).toEqual(['Off', 'Automatic', 'Directed']);
  expect(panel.querySelector('input')).toBeNull();
  act(() => {
    mode.value = 'automatic';
    mode.dispatchEvent(new Event('change', { bubbles: true }));
  });
  expect(write).toHaveBeenCalledWith({ speechMode: 'automatic' });
  render({ speechMode: 'automatic' });
  expect(panel.textContent).toContain('nearby narration');
  const slider = panel.querySelector('input')!;
  act(() => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')!.set!.call(slider, '65');
    slider.dispatchEvent(new Event('input', { bubbles: true }));
  });
  expect(slider.getAttribute('aria-valuetext')).toEqual('65%');
  act(() => slider.dispatchEvent(new KeyboardEvent('keyup', { bubbles: true, key: 'ArrowLeft' })));
  expect(write).toHaveBeenLastCalledWith({ expressionIntensity: 65 });
  render({ speechMode: 'directed', saving: true });
  expect(panel.textContent).toContain('Cues stay visible');
  expect(panel.querySelector('button')?.disabled).toBe(true);
  render({ speechMode: 'directed', expressionIntensity: 65 });
  expect(panel.querySelector('button')?.disabled).toBe(false);
  expect(slider.value).toBe('65');
});

test('engine limits are visible before playback', () => {
  render({ speechMode: 'automatic', expressionReady: false, expressionEngine: 'plain' });
  expect(panel.querySelector('input')).toBeNull();
  expect(panel.textContent).toContain('skips cues');
  render({ speechMode: 'directed', expressionReady: false, expressionEngine: 'gpt-4o-mini-tts' });
  expect(panel.textContent).toContain('January 6, 2027');
  expect(panel.querySelector('button')).toBeNull();
  render({ speechMode: 'directed', expressionReady: false, ttsEnabled: false });
  expect(panel.textContent).toContain('Turn on text-to-speech');
});

test.each(['lostpointercapture', 'change'])('slider release by %s commits the last edit only once', (event) => {
  render({ speechMode: 'directed', expressionIntensity: 70 });
  const slider = panel.querySelector('input')!;
  act(() => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')!.set!.call(slider, '95');
    slider.dispatchEvent(new Event('input', { bubbles: true }));
  });
  expect(write).not.toHaveBeenCalled();
  act(() => slider.dispatchEvent(new Event(event, { bubbles: true })));
  act(() => slider.dispatchEvent(new Event('focusout', { bubbles: true })));
  expect(write).toHaveBeenCalledTimes(1);
  expect(write).toHaveBeenCalledWith({ expressionIntensity: 95 });
});
