// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
// @vitest-environment jsdom

import { expect, it } from 'vitest';
import { markWord, paragraphRanges, unpackNarration, wordRange } from './useSceneNarration';

it('reads the big-endian cue header without consuming any WAV bytes', async () => {
  const meta = new TextEncoder().encode(JSON.stringify({ type: 'audio/wav', cues: [[120, 3, 7]] }));
  const header = new DataView(new ArrayBuffer(4));
  header.setUint32(0, meta.length);
  const type = 'application/x-porch-narration';
  const { audio, cues } = await unpackNarration(new Blob([header, meta, 'RIFF'], { type }));
  expect(cues).toEqual([[120, 3, 7]]);
  expect(audio.type).toBe('audio/wav');
  expect(await audio.text()).toBe('RIFF');
  await expect(unpackNarration(new Blob([header, meta], { type }))).rejects.toThrow();
  expect((await unpackNarration(audio)).cues).toEqual([]);
});

it('targets the correct instance of a repeated paragraph after trimming and Unicode', () => {
  const scene = document.createElement('section');
  scene.innerHTML = '<p>🌧 The rain.</p><p>🌧 The rain.</p>';
  const text = '  🌧 The rain.  \n\n  🌧 The rain.';
  const start = text.lastIndexOf('rain');
  const range = wordRange(paragraphRanges(scene, text), start, start + 4);
  expect(range?.toString()).toBe('rain');
  expect(range?.startContainer.parentElement).toBe(scene.lastElementChild);
  const clear = markWord(range!);
  expect(scene.querySelector('mark')?.textContent).toBe('rain');
  clear();
  expect(scene.lastElementChild?.childNodes.length).toBe(1);
  expect(scene.querySelector('mark')).toBeNull();
});
