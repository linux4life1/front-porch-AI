// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { api } from '../../api/client';
import { ZonosAccentFields } from '../ZonosAccentFields';
import { CreateVoiceButton } from './CreateVoice';
import { useCharacterVoices } from './useCharacterVoices';

let root: Root;
let container: HTMLDivElement;

beforeEach(() => {
  vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);
  container = document.createElement('div');
  document.body.append(container);
  root = createRoot(container);
  vi.spyOn(api, 'get').mockResolvedValue({ creatorChatStatus: 'Ready for chat.' });
});

afterEach(() => {
  act(() => root.unmount());
  container.remove();
  vi.useRealTimers();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

const target = 'character/123';
const pending = { target, draft: 'draft', take: 'one', name: 'Station keeper' };

test('chat reports verification until the model check finishes, then stops polling', async () => {
  vi.useFakeTimers();
  vi.spyOn(api, 'post').mockResolvedValue({ owner: true });
  const status = vi.mocked(api.get)
    .mockResolvedValueOnce({ zonosModel: { phase: 'checking' }, creatorChatStatus: 'Checking ZONOS3 for chat…' })
    .mockResolvedValueOnce({ zonosModel: { phase: 'ready' }, creatorChatStatus: 'Ready for chat.' });
  function Editor() {
    const { voiceStatus } = useCharacterVoices(target);
    return <CreateVoiceButton target={target} accent={null} pending={pending} onChange={vi.fn()} voiceStatus={voiceStatus} />;
  }
  await act(async () => root.render(<Editor />));
  expect(container.textContent).toContain('Checking ZONOS3');
  expect(container.textContent).not.toContain('Ready for chat.');
  await act(async () => { await vi.advanceTimersByTimeAsync(1500); });
  expect(container.textContent).toContain('Ready for chat.');
  expect(container.textContent).toContain('Station keeper · Pending save');
  await act(async () => { await vi.advanceTimersByTimeAsync(5000); });
  expect(status).toHaveBeenCalledTimes(2);
});

test('a late guest check never offers an owner action, even while waiting', async () => {
  let resolve!: (value: { owner: boolean }) => void;
  vi.spyOn(api, 'post').mockReturnValue(new Promise((done) => { resolve = done; }));
  await act(async () => root.render(<CreateVoiceButton target={target} accent={null} pending={null} onChange={vi.fn()} />));
  const button = container.querySelector('button')!;
  expect(button.disabled).toBe(true);
  await act(async () => resolve({ owner: false }));
  expect(button.disabled).toBe(true);
  expect(container.textContent).toContain('Only the host owner');
  expect(container.textContent).not.toContain('Manage voices');
});

test('an unsuccessful Undo preserves the pending take, editor action and keyboard focus', async () => {
  vi.spyOn(api, 'post').mockResolvedValue({ owner: true });
  const change = vi.fn().mockResolvedValue(false);
  await act(async () => root.render(<CreateVoiceButton target={target} accent={null} pending={pending} onChange={change}
    previousLabel="Moonlight" saveAction="Create character" />));
  expect(container.textContent).toContain('Undo restores Moonlight. Create character adds this voice');
  const undo = [...container.querySelectorAll('button')].find((button) => button.textContent === 'Undo')!;
  await act(async () => undo.click());
  expect(change).toHaveBeenCalledWith(null);
  expect(document.activeElement).toBe(undo);
  expect(container.textContent).toContain('Station keeper · Pending save');
});

test('a recovered take needs an explicit choice before it can replace the assignment', async () => {
  vi.spyOn(api, 'post').mockResolvedValue({ owner: true });
  const use = vi.fn();
  const change = vi.fn();
  await act(async () => root.render(<CreateVoiceButton target={target} accent={null} pending={{ ...pending, restored: true }}
    onUseRecovered={use} onChange={change} />));
  expect(container.textContent).toContain('Re-enter any unsaved card edits');
  expect(container.textContent).not.toContain('Pending save');
  expect(container.textContent).toContain('Discard');
  const recover = [...container.querySelectorAll('button')].find((button) => button.textContent === 'Use recovered voice')!;
  await act(async () => recover.click());
  expect(use).toHaveBeenCalledOnce();
  expect(change).not.toHaveBeenCalled();
  expect(document.activeElement).toBe(container.querySelector('button'));
});

test('Undo names a built-in voice even when the active engine omits it', async () => {
  vi.spyOn(api, 'post').mockResolvedValue({ owner: true });
  await act(async () => root.render(<CreateVoiceButton target={target} accent={null} pending={pending}
    previous="savannah" previousLabel="savannah" onChange={vi.fn()} />));
  expect(container.textContent).toContain('Undo restores Savannah.');
  expect(container.textContent).toContain('Save adds this voice to the shared library.');
});

test('pending dialogue explains missing steering even with chat speech off, then clears on repair', async () => {
  const render = (ready: boolean) => root.render(<ZonosAccentFields pendingVoice={pending} value={{ id: 'irish', strength: 1.5 }}
    onChange={vi.fn()} previewAvailable={false} steeringReady={ready} />);
  await act(async () => render(false));
  expect(container.textContent).toContain('Preview this voice');
  expect(container.textContent).toContain('Dialogue uses the voice’s own accent');
  await act(async () => render(true));
  expect(container.textContent).not.toContain('Accent steering is unavailable');
});
