// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { expect, it } from 'vitest';
import { playParts, type CastPart } from './zonosSpeech';

const parts = [
  { text: 'The bell rings.' },
  { text: '“Hurry!”', voiceKey: 'af_bella' },
  { text: '“Wait!”', voiceKey: 'am_adam' },
];

function playback() {
  const calls: CastPart[] = [];
  const release: (() => void)[] = [];
  const request = new AbortController();
  const done = playParts(parts, request.signal, (part) => new Promise<void>((resolve) => {
    calls.push(part);
    release.push(resolve);
  }));
  return { calls, release, done, stop: () => request.abort() };
}

it('schedules the exact passage and voice after each audio completion', async () => {
  const queue = playback();
  for (let i = 0; i < parts.length; i++) {
    expect(queue.calls).toEqual(parts.slice(0, i + 1));
    queue.release[i]();
    await Promise.resolve();
  }
  await queue.done;
  expect(queue.calls).toEqual(parts);
});

it('stops the whole passage, even when the interrupted voice finishes after a new request starts', async () => {
  const old = playback();
  old.release[0]();
  await Promise.resolve();
  old.stop();
  const current = playback();
  old.release[1]();
  await expect(old.done).rejects.toMatchObject({ name: 'AbortError' });
  expect(old.calls).toEqual(parts.slice(0, 2));
  expect(current.calls).toEqual(parts.slice(0, 1));
  current.stop();
  current.release[0]();
  await expect(current.done).rejects.toMatchObject({ name: 'AbortError' });
  expect(current.calls).toHaveLength(1);
});
