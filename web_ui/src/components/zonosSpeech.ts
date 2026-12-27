// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { parseApiErrorBody } from '../api/client';
import { markVoicePlaying, trackVoice } from './voiceActivity';
import type { ZonosAccent } from './ZonosAccentFields';

const pcmType = 'application/x-front-porch-pcm';
let stopCurrent: (() => void) | undefined;

function untilAbort<T>(promise: Promise<T>, signal: AbortSignal): Promise<T> {
  signal.throwIfAborted();
  return new Promise((resolve, reject) => {
    const abort = () => reject(signal.reason);
    signal.addEventListener('abort', abort, { once: true });
    promise.then(resolve, reject).finally(() => signal.removeEventListener('abort', abort));
  });
}

async function playPcm(response: Response, context: AudioContext, signal: AbortSignal) {
  const rate = Number(response.headers.get('X-Sample-Rate'));
  if (!Number.isInteger(rate) || rate < 22050 || rate > 88200 || !response.body) {
    throw new Error('The host returned an unsupported audio stream.');
  }
  const reader = response.body.getReader();
  const sources = new Set<AudioBufferSourceNode>();
  const setPlaying = markVoicePlaying();
  let scheduledUntil = context.currentTime;
  let remainder: number | undefined;
  let heard = false;

  try {
    for (;;) {
      while (sources.size > 3) {
        const ms = Math.max(10, (scheduledUntil - context.currentTime - 0.2) * 1000);
        await untilAbort(new Promise((resolve) => setTimeout(resolve, ms)), signal);
      }
      const { done, value } = await reader.read().catch(() => {
        const message = heard
          ? 'The host interrupted speech playback.'
          : 'The host could not start ZONOS3 speech. Check Voice & Media on the host.';
        throw new Error(message);
      });
      signal.throwIfAborted();
      if (done) break;
      const bytes = new Uint8Array(value.length + (remainder === undefined ? 0 : 1));
      if (remainder !== undefined) bytes[0] = remainder;
      bytes.set(value, bytes.length - value.length);
      const length = Math.floor(bytes.length / 2);
      remainder = bytes.length % 2 === 1 ? bytes[bytes.length - 1] : undefined;
      if (length === 0) continue;
      const data = new DataView(bytes.buffer);
      const buffer = context.createBuffer(1, length, rate);
      const channel = buffer.getChannelData(0);
      for (let index = 0; index < length; index++) channel[index] = data.getInt16(index * 2, true) / 32768;
      const source = context.createBufferSource();
      source.buffer = buffer;
      source.connect(context.destination);
      source.addEventListener('ended', () => {
        sources.delete(source);
        source.disconnect();
      }, { once: true });
      sources.add(source);
      const start = Math.max(context.currentTime + 0.02, scheduledUntil);
      source.start(start);
      scheduledUntil = start + buffer.duration;
      heard = true;
      setPlaying(true);
    }
    if (!heard) throw new Error('The host produced no speech.');
    if (remainder !== undefined) throw new Error('The host returned incomplete audio.');
    const remaining = [...sources];
    const tail = remaining[remaining.length - 1];
    if (tail) await untilAbort(new Promise<void>((resolve) => tail.addEventListener('ended', () => resolve(), { once: true })), signal);
  } finally {
    for (const source of sources) source.stop();
    setPlaying(false);
    await reader.cancel().catch(() => undefined);
  }
}

async function playFile(response: Response, signal: AbortSignal) {
  const blob = await response.blob();
  signal.throwIfAborted();
  const url = URL.createObjectURL(blob);
  const audio = new Audio(url);
  trackVoice(audio);
  try {
    await untilAbort(audio.play(), signal);
    if (!audio.ended) {
      await untilAbort(new Promise<void>((resolve, reject) => {
        audio.addEventListener('ended', () => resolve(), { once: true });
        audio.addEventListener('error', () => reject(new Error('The browser could not play the audio.')), { once: true });
      }), signal);
    }
  } finally {
    audio.pause();
    URL.revokeObjectURL(url);
  }
}

export function speakMessage(text: string, messageIndex?: number, speechRef?: string, warn?: (message: string) => void) {
  return playSpeech('/api/tts/speak', { text, messageIndex, speechRef }, warn);
}

export function previewExpression() {
  return playSpeech('/api/voice/zonos/preview', { expression: true });
}

export type CastPart = { text: string; voiceKey?: string };
export async function playParts(parts: CastPart[], signal: AbortSignal, speak: (part: CastPart) => Promise<void>) {
  for (const part of parts) {
    signal.throwIfAborted();
    if (part.text.trim()) await speak(part);
  }
}

export function playCast(data: object, warn?: (message: string) => void) {
  return playSpeech('/api/tts/speak', data, warn, true);
}

export function previewZonosVoice(voiceKey: string | undefined, zonosAccent: ZonosAccent | null) {
  return playSpeech('/api/voice/zonos/preview', { voiceKey, zonosAccent });
}

function playSpeech(path: string, body: object, warn?: (message: string) => void, cast = false) {
  const controller = new AbortController();
  const stop = () => controller.abort();
  const { signal } = controller;
  // Resume during the button gesture for browsers that suspend new contexts.
  const context = typeof AudioContext === 'undefined' ? undefined : new AudioContext();
  const ready = context?.resume();
  void ready?.catch(() => undefined);
  // Keep ownership through fetching, all clips and the gaps between them.
  const activity = markVoicePlaying();
  activity(true);
  signal.addEventListener('abort', () => activity(false), { once: true });
  stopCurrent?.();
  stopCurrent = stop;
  const finished = (async () => {
    try {
      const play = async (payload: object) => {
        const response = await fetch(path, {
          method: 'POST',
          credentials: 'include',
          headers: { 'Content-Type': 'application/json', ...(context ? { Accept: pcmType } : {}) },
          body: JSON.stringify(payload),
          signal,
        });
        if (!response.ok) throw parseApiErrorBody(await response.text(), response.status);
        if (response.status === 204) return;
        const notice = response.headers.get('X-Voice-Warning');
        if (notice && !signal.aborted) warn?.(decodeURIComponent(notice));
        if (context && response.headers.get('content-type')?.startsWith(pcmType)) {
          await untilAbort(ready!, signal);
          await playPcm(response, context, signal);
        } else {
          await playFile(response, signal);
        }
      };
      if (!cast) return await play(body);
      const response = await fetch('/api/voice/cast', {
        method: 'POST', credentials: 'include', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body), signal,
      });
      if (!response.ok) throw parseApiErrorBody(await response.text(), response.status);
      const { parts, original } = await response.json() as { parts: CastPart[]; original?: boolean };
      const castRef = 'speechRef' in body ? body.speechRef : undefined;
      if (original && castRef) {
        return await play(body);
      }
      const accent = !castRef && 'zonosAccent' in body ? body.zonosAccent : undefined;
      const narrator = 'narrator' in body ? body.narrator : undefined;
      await playParts(parts, signal, (part) => play({
        ...part, castRef, castPart: true,
        zonosAccent: (part.voiceKey || null) === (narrator || null) ? accent : undefined,
      }));
    } catch (error) {
      if (!signal.aborted) throw error;
    } finally {
      if (stopCurrent === stop) stopCurrent = undefined;
      stop();
      await context?.close();
    }
  })();
  return { stop, finished };
}
