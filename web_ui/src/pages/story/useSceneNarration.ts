// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
import { useCallback, useEffect, useRef, useState } from 'react';
import { api } from '../../api/client';
import { splitParagraphs } from './paragraphs';

export interface NarrationScene {
  ai: number;
  si: number;
  text: string;
}

type Cue = [number, number, number];
type Clip = { audio: Blob; cues: Cue[] };

export async function unpackNarration(blob: Blob): Promise<Clip> {
  if (!blob.type.startsWith('application/x-porch-narration')) return { audio: blob, cues: [] };
  const length = new DataView(await blob.slice(0, 4).arrayBuffer()).getUint32(0);
  if (length + 4 >= blob.size) throw new Error('Incomplete narration audio.');
  const meta: { type: string; cues: Cue[] } = JSON.parse(await blob.slice(4, 4+length).text());
  return { audio: blob.slice(4+length, blob.size, meta.type), cues: meta.cues };
}

// The printed paragraphs trim whitespace. Preserve the original offsets,
// including repeated paragraphs and blank lines, for host word positions.
export function paragraphRanges(scene: HTMLElement, text: string) {
  const nodes = scene.querySelectorAll('p');
  let cursor = 0;
  return splitParagraphs(text).map((paragraph, i) => {
    const start = text.indexOf(paragraph, cursor);
    cursor = start + paragraph.length;
    return { paragraph: nodes[i], start, end: cursor };
  });
}

export function wordRange(parts: ReturnType<typeof paragraphRanges>, start: number, end: number) {
  const part = parts.find(p => p.start <= start && p.end > start);
  const node = part?.paragraph?.firstChild;
  if (!part || !node || node.nodeType !== Node.TEXT_NODE || (node.textContent?.length ?? 0) < part.end-part.start) return null;
  const range = document.createRange();
  range.setStart(node, start-part.start);
  range.setEnd(node, Math.min(end, part.end)-part.start);
  return range;
}

// Restore the original single text node before measuring the next word.
// A CSS Highlight can exist in WebKit's registry without painting in columns.
export function markWord(range: Range) {
  const mark = document.createElement('mark');
  mark.className = 'story-word';
  range.surroundContents(mark);
  range.selectNodeContents(mark);
  return () => {
    const parent = mark.parentNode;
    if (parent) {
      mark.replaceWith(...mark.childNodes);
      parent.normalize();
    }
  };
}

export function useSceneNarration(
  id: string, scenes: NarrationScene[], onJump: (ai: number, si: number) => void,
  element: (idx: number) => HTMLElement | null, follow?: (range: Range) => void,
) {
  const [reading, setReading] = useState(false);
  const [current, setCurrent] = useState(0);
  const [buffering, setBuffering] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const session = useRef<AbortController | null>(null);
  const track = useRef(follow);
  track.current = follow;

  const stop = useCallback(() => {
    session.current?.abort();
    session.current = null;
    setReading(false);
    setBuffering(false);
  }, []);

  const start = useCallback(async (from = 0, offset = 0) => {
    if (session.current || !scenes.length) return;
    const owner = new AbortController();
    const { signal } = owner;
    session.current = owner;
    setReading(true);
    setError(null);
    const load = async (idx: number, at = 0) => {
      const sc = scenes[idx];
      const requestId = Array.from(crypto.getRandomValues(new Uint32Array(4))).join('-');
      const cancel = () => {
        void api.post(`/api/stories/${id}/narrate/cancel/${requestId}`).catch(() => {});
      };
      signal.addEventListener('abort', cancel, { once: true });
      try {
        const blob = await api.postForBlob(`/api/stories/${id}/narrate`, {
          requestId, actIndex: sc.ai, sceneIndex: sc.si, timed: true, scroll: !follow, from: at,
        });
        return await unpackNarration(blob);
      } catch (e) {
        return e instanceof Error ? e : new Error('Could not generate narration.');
      } finally {
        signal.removeEventListener('abort', cancel);
      }
    };
    let context: AudioContext | undefined;
    try {
      // Resume within the click gesture, before generation. Some WebKit
      // players reject WAV blob URLs even when Web Audio decodes them.
      context = new AudioContext();
      await context.resume();
      if (signal.aborted) return;
      const clock = context;
      let pending = load(from, offset);
      for (let i=from; i<scenes.length && !signal.aborted; i++) {
        const sc = scenes[i];
        setCurrent(i);
        if (i !== from || !offset) onJump(sc.ai, sc.si);
        setBuffering(true);
        const clip = await pending;
        if (signal.aborted) return;
        if (clip instanceof Error) throw clip;
        setBuffering(false);
        const scene = element(i);
        const parts = scene ? paragraphRanges(scene, sc.text) : [];
        const buffer = await clock.decodeAudioData(await clip.audio.arrayBuffer());
        if (signal.aborted) return;
        const source = clock.createBufferSource();
        source.buffer = buffer;
        source.connect(clock.destination);
        const started = clock.currentTime;
        let clearWord: (() => void) | undefined;
        let frame = 0;
        let cursor = -1;
        const tick = () => {
          const ms = (clock.currentTime - started) * 1000;
          let next = cursor;
          while (next+1 < clip.cues.length && clip.cues[next+1][0] <= ms) next++;
          if (cursor !== next) {
            cursor = next;
            const [, a, b] = clip.cues[cursor];
            clearWord?.();
            clearWord = undefined;
            const range = wordRange(parts,a,b);
            if (range) {
              clearWord = markWord(range);
              if (track.current) track.current(range);
              else {
                const rect = range.getBoundingClientRect();
                if (rect.bottom > window.innerHeight-90 || rect.top < 64) (range.startContainer as HTMLElement).scrollIntoView({ block: 'center' });
              }
            }
          }
          frame = requestAnimationFrame(tick);
        };
        let finish: (() => void) | undefined;
        try {
          await new Promise<void>(resolve => {
            finish = () => resolve();
            signal.addEventListener('abort', finish, { once: true });
            source.onended = finish;
            source.start();
            if (i + 1 < scenes.length) pending = load(i + 1);
            tick();
          });
        } finally {
          if (finish) signal.removeEventListener('abort', finish);
          cancelAnimationFrame(frame);
          source.onended = null;
          source.stop();
          source.disconnect();
          clearWord?.();
        }
      }
    } catch (e) {
      if (!signal.aborted) setError(e instanceof Error ? e.message : 'Could not read aloud.');
    } finally {
      if (owner === session.current) stop();
      if (context && context.state !== 'closed') await context.close();
    }
  }, [element, follow, id, onJump, scenes, stop]);

  useEffect(() => () => { session.current?.abort(); session.current = null; }, [id]);
  return { reading, current, buffering, error, total: scenes.length, start, stop };
}
