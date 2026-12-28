// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { expect, it, vi } from 'vitest';
import { waitForVoiceIdle } from './voiceActivity';
import { playCast, playParts, type CastPart } from './zonosSpeech';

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

it('a new cast request stops the earlier request and a late response cannot take over its Stop control', async () => {
  const pending: { ref: string; signal: AbortSignal; finish: () => void }[] = [];
  vi.stubGlobal('fetch', async (path: string, init: RequestInit) => {
    if (path === '/api/voice/cast') return Response.json({ parts });
    const payload = JSON.parse(init.body as string);
    return new Promise<Response>((resolve) => {
      pending.push({ ref: payload.castRef, signal: init.signal!, finish: () => resolve(new Response(null, { status: 204 })) });
    });
  });
  try {
    const first = playCast({ speechRef: 'old' });
    await vi.waitFor(() => expect(pending).toHaveLength(1));
    pending[0].finish();
    await vi.waitFor(() => expect(pending).toHaveLength(2));
    const second = playCast({ speechRef: 'new' });
    expect(pending[1].signal.aborted).toBe(true);
    await vi.waitFor(() => expect(pending).toHaveLength(3));
    pending[1].finish();
    await first.finished;
    expect(pending[2].signal.aborted).toBe(false);
    second.stop();
    expect(pending[2].signal.aborted).toBe(true);
    pending[2].finish();
    await second.finished;
    expect(pending.map((part) => part.ref)).toEqual(['old', 'old', 'new']);
  } finally {
    vi.unstubAllGlobals();
  }
});

it('holds voice design until the final downloaded clip ends and releases on Stop', async () => {
  const clips: Clip[] = [];
  class Clip extends EventTarget {
    ended = false;
    async play() { clips.push(this); this.dispatchEvent(new Event('playing')); }
    pause() { this.dispatchEvent(new Event('pause')); }
    end() { this.ended = true; this.dispatchEvent(new Event('ended')); }
  }
  vi.stubGlobal('Audio', Clip);
  vi.stubGlobal('URL', { createObjectURL: () => 'mock:take', revokeObjectURL: () => undefined });
  vi.stubGlobal('fetch', async (path: string) =>
    path === '/api/voice/cast' ? Response.json({ parts: parts.slice(0, 2) }) : new Response('wav'));
  const designer = vi.fn();
  const audition = vi.fn();
  const cancelled = new AbortController();
  try {
    const playing = playCast({ speechRef: 'reply' });
    await vi.waitFor(() => expect(clips).toHaveLength(1));
    const waiting = waitForVoiceIdle(new AbortController().signal).then(designer);
    const abandoned = waitForVoiceIdle(cancelled.signal);
    cancelled.abort();
    await expect(abandoned).rejects.toMatchObject({ name: 'AbortError' });
    clips[0].end();
    await vi.waitFor(() => expect(clips).toHaveLength(2));
    expect(designer).not.toHaveBeenCalled();
    clips[1].end();
    await Promise.all([playing.finished, waiting]);
    expect(designer).toHaveBeenCalledTimes(1);
    const preview = playCast({ speechRef: 'next' });
    await vi.waitFor(() => expect(clips).toHaveLength(3));
    const queued = waitForVoiceIdle(new AbortController().signal).then(audition);
    expect(audition).not.toHaveBeenCalled();
    preview.stop();
    await Promise.all([preview.finished, queued]);
    expect(audition).toHaveBeenCalledTimes(1);
  } finally {
    vi.unstubAllGlobals();
  }
});

it('applies the editor accent only to the narrator in an opening preview', async () => {
  const sent: { voiceKey?: string; zonosAccent?: object }[] = [];
  const accent = { id: 'irish', strength: 1.5 };
  vi.stubGlobal('fetch', async (path: string, init: RequestInit) => {
    if (path === '/api/voice/cast') return Response.json({ parts });
    sent.push(JSON.parse(init.body as string));
    return new Response(null, { status: 204 });
  });
  try {
    await playCast({ narrator: '', zonosAccent: accent }).finished;
    expect(sent.map((payload) => payload.zonosAccent)).toEqual([accent, undefined, undefined]);
    expect(sent.map((payload) => payload.voiceKey)).toEqual([undefined, 'af_bella', 'am_adam']);
  } finally {
    vi.unstubAllGlobals();
  }
});
