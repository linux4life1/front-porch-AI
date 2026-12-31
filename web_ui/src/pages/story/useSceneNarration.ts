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
type Clip = { audio: Blob; cues: Cue[]; next?: number };

export async function unpackNarration(blob: Blob): Promise<Clip> {
  if (!blob.type.startsWith('application/x-porch-narration')) return { audio: blob, cues: [] };
  const length = new DataView(await blob.slice(0, 4).arrayBuffer()).getUint32(0);
  if (length + 4 >= blob.size) throw new Error('Incomplete narration audio.');
  const meta: { type: string; cues: Cue[]; next?: number } = JSON.parse(await blob.slice(4, 4+length).text());
  return { audio: blob.slice(4+length, blob.size, meta.type), cues: meta.cues, next: meta.next };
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

type Bookmark = { ai: number; si: number; offset: number };

export function resumePoint(scenes: NarrationScene[], mark: Bookmark | null) {
  if (!mark || !Number.isInteger(mark.offset) || mark.offset < 0) return null;
  const index = scenes.findIndex(s => s.ai === mark.ai && s.si === mark.si && mark.offset < s.text.length);
  return index < 0 ? null : { index, offset: mark.offset };
}

function savedPosition(key: string): Bookmark | null {
  try {
    return JSON.parse(localStorage.getItem(key) ?? 'null');
  } catch (error) {
    console.warn('Could not load the reading position', error);
    return null;
  }
}

export function useSceneNarration(
  id: string, scenes: NarrationScene[], onJump: (ai: number, si: number) => void,
  element: (idx: number) => HTMLElement | null, follow?: (range: Range) => void,
) {
  const key = 'story-narration-' + id;
  const [resume, setResume] = useState(() => !!resumePoint(scenes, savedPosition(key)));
  const [paused, setPaused] = useState(false);
  const clockRef = useRef<AudioContext | null>(null);
  const mark = useRef<Bookmark | null>(null);
  const save = useCallback((value: Bookmark | null) => {
    try {
      if (value) localStorage.setItem(key, JSON.stringify(value));
      else localStorage.removeItem(key);
    } catch (error) {
      console.warn('Could not save the reading position', error);
    }
  }, [key]);
  const [reading, setReading] = useState(false);
  const [current, setCurrent] = useState(0);
  const [buffering, setBuffering] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const session = useRef<AbortController | null>(null);
  const track = useRef(follow);
  track.current = follow;

  const stop = useCallback((keep = false) => {
    session.current?.abort();
    session.current = null;
    clockRef.current = null;
    const last = keep ? mark.current ?? savedPosition(key) : null;
    save(last);
    mark.current = null;
    setResume(!!last);
    setPaused(false);
    setReading(false);
    setBuffering(false);
  }, [key, save]);

  const pause = useCallback(async (hide = false) => {
    const clock = clockRef.current;
    if (!clock || buffering) {
      stop(true);
      return;
    }
    try {
      await clock.suspend();
      if (clockRef.current !== clock) return;
      save(mark.current);
      setPaused(true);
      if (hide) {
        setReading(false);
        setResume(true);
      }
    } catch (error) {
      setError(String(error));
    }
  }, [buffering, save, stop]);

  const start = useCallback(async (from = 0, offset = 0) => {
    if (paused && clockRef.current) {
      const clock = clockRef.current;
      try {
        await clock.resume();
        if (clockRef.current !== clock) return;
        setPaused(false);
        setReading(true);
        setResume(false);
      } catch (error) {
        setError(String(error));
      }
      return;
    }
    if (session.current || !scenes.length) return;
    const saved = resumePoint(scenes, savedPosition(key));
    if (saved) {
      from = saved.index;
      offset = saved.offset;
    }
    setResume(false);
    setBuffering(true);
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
          requestId, actIndex: sc.ai, sceneIndex: sc.si, timed: true, incremental: true, scroll: !follow, from: at,
        });
        return await unpackNarration(blob);
      } catch (e) {
        return e instanceof Error ? e : new Error('Could not generate narration.');
      } finally {
        signal.removeEventListener('abort', cancel);
      }
    };
    let failed = false;
    let context: AudioContext | undefined;
    try {
      // Resume within the click gesture, before generation. Some WebKit
      // players reject WAV blob URLs even when Web Audio decodes them.
      context = new AudioContext();
      await context.resume();
      if (signal.aborted) return;
      const clock = context;
      clockRef.current = clock;
      let i = from;
      let at = offset;
      let end = clock.currentTime;
      let first = true;
      const queue: { start: number; index: number; clip: Clip; jump: boolean; done: Promise<void> }[] = [];
      let clearWord: (() => void) | undefined;
      let frame = 0;
      let cursor = -1;
      let playing: typeof queue[number] | undefined;
      let parts: ReturnType<typeof paragraphRanges> = [];
      const tick = () => {
        const time = clock.currentTime;
        let item = queue[0];
        for (const entry of queue) if (entry.start <= time) item = entry;
        if (item && item !== playing) {
          clearWord?.();
          clearWord = undefined;
          playing = item;
          cursor = -1;
          setCurrent(item.index);
          const sc = scenes[item.index];
          if (item.jump) onJump(sc.ai, sc.si);
          const scene = element(item.index);
          parts = scene ? paragraphRanges(scene, sc.text) : [];
        }
        if (item) {
          const ms = (time - item.start) * 1000;
          const { cues } = item.clip;
          let next = cursor;
          while (next+1 < cues.length && cues[next+1][0] <= ms) next++;
          if (cursor !== next) {
            cursor = next;
            const [, a, b] = cues[cursor];
            const sc = scenes[item.index];
            mark.current = { ai: sc.ai, si: sc.si, offset: a };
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
        }
        frame = requestAnimationFrame(tick);
      };
      try {
        tick();
        // Schedule on the audio clock before the previous buffer ends.
        // Suspending the context freezes both the sound and its timeline.
        while (i < scenes.length && !signal.aborted) {
          const clip = await load(i, at);
          if (signal.aborted) return;
          if (clip instanceof Error) throw clip;
          if (!clip.audio.size) {
            i++;
            at = 0;
            first = true;
            continue;
          }
          const buffer = await clock.decodeAudioData(await clip.audio.arrayBuffer());
          if (signal.aborted) return;
          const source = clock.createBufferSource();
          source.buffer = buffer;
          source.connect(clock.destination);
          const start = Math.max(clock.currentTime, end);
          const done = new Promise<void>(resolve => {
            const finish = () => {
              signal.removeEventListener('abort', finish);
              source.disconnect();
              resolve();
            };
            signal.addEventListener('abort', finish, { once: true });
            source.onended = finish;
          });
          queue.push({ start, index: i, clip, jump: first && (!at || !follow), done });
          source.start(start);
          end = start + buffer.duration;
          setBuffering(false);
          if (clip.next !== undefined && clip.next > at && clip.next < scenes[i].text.length) {
            at = clip.next;
            first = false;
          } else {
            i++;
            at = 0;
            first = true;
          }
          if (queue.length >= 3) {
            await queue[0].done;
            queue.shift();
          }
        }
        await queue[queue.length - 1]?.done;
      } finally {
        cancelAnimationFrame(frame);
        clearWord?.();
      }
    } catch (e) {
      failed = true;
      if (!signal.aborted) setError(e instanceof Error ? e.message : 'Could not read aloud.');
    } finally {
      if (owner === session.current) stop(failed);
      if (context && context.state !== 'closed') await context.close();
    }
  }, [element, follow, id, key, onJump, paused, scenes, stop]);

  useEffect(() => {
    const persist = () => { if (mark.current) save(mark.current); };
    window.addEventListener('pagehide', persist);
    return () => {
      window.removeEventListener('pagehide', persist);
      persist();
      session.current?.abort();
      session.current = null;
      clockRef.current = null;
    };
  }, [save]);
  return { reading, current, buffering, error, paused, pause, resume, total: scenes.length, start, stop };
}
