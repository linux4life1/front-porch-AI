// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a character's voice is playing on this device right now, so the
// scene sound can duck under it (docs/design/ambient-stage.md §5). The
// Speak button hands each voice clip it plays to trackVoice; anyone can
// listen with onVoiceActivity.

const playing = new Set<object>();
const listeners = new Set<(speaking: boolean) => void>();

function emit(): void {
  const speaking = playing.size > 0;
  for (const l of listeners) l(speaking);
}

/** Follows one voice clip from its first sound to its end, pause or failure. */
export function trackVoice(el: HTMLMediaElement): void {
  const start = () => {
    if (playing.has(el)) return;
    playing.add(el);
    emit();
  };
  const stop = () => {
    if (playing.delete(el)) emit();
  };
  el.addEventListener('playing', start);
  el.addEventListener('pause', stop);
  el.addEventListener('ended', stop);
  el.addEventListener('error', stop);
}

/** Tracks speech delivered through Web Audio without a media element. */
export function markVoicePlaying(): (speaking: boolean) => void {
  const token = {};
  return (speaking) => {
    if (speaking && !playing.has(token)) {
      playing.add(token);
      emit();
    } else if (!speaking && playing.delete(token)) {
      emit();
    }
  };
}

/** Whether any tracked voice clip is playing now. */
export function isVoicePlaying(): boolean {
  return playing.size > 0;
}

/** Calls back with true when a voice starts and false when the last one stops; returns the unsubscribe. */
export function onVoiceActivity(listener: (speaking: boolean) => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

/** Wait for the entire local utterance, including gaps between downloaded clips.
 * Superseding speech claims activity before releasing the old request. */
export async function waitForVoiceIdle(signal: AbortSignal) {
  signal.throwIfAborted();
  while (isVoicePlaying()) {
    await new Promise<void>((resolve, reject) => {
      const release = () => {
        unsubscribe();
        signal.removeEventListener('abort', cancel);
      };
      const cancel = () => { release(); reject(signal.reason); };
      const unsubscribe = onVoiceActivity((speaking) => {
        if (!speaking) { release(); resolve(); }
      });
      signal.addEventListener('abort', cancel, { once: true });
    });
    signal.throwIfAborted();
  }
}
