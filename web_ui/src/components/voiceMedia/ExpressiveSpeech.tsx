// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useEffect, useRef, useState } from 'react';
import { previewExpression } from '../zonosSpeech';
import type { VoiceMediaPatch, VoiceMediaStatus } from './useVoiceMediaWire';

const help = {
  off: 'Use the usual voice. Choose Automatic to follow the mood or Directed to follow speaker cues.',
  automatic: 'Follow dialogue and nearby narration. Try “Stay close,” she whispered.',
  directed: 'Ask characters to add cues like *whispers* before dialogue. You can also use [happy] or [neutral]. Cues stay visible in chat.',
};

function note(s: VoiceMediaStatus) {
  if (!s.ttsEnabled) return 'Turn on text-to-speech to hear replies.';
  switch (s.expressionEngine) {
    case 'zonos3': return s.expressionReady
      ? 'ZONOS3 changes tone and pace locally. Sound cues like [laughs] are skipped.'
      : 'Install or repair ZONOS3 and use an up-to-date app to hear expression.';
    case 'eleven_v3': return 'ElevenLabs v3 can perform sounds like [laughs]. Speech uses your connected account.';
    case 'gpt-4o-mini-tts': return 'Your provider receives delivery instructions and may bill each change of tone separately. OpenAI plans to retire this model on January 6, 2027.';
    default: return 'This voice skips cues and reads the words normally. Choose ZONOS3 or ElevenLabs v3 for expression.';
  }
}

export function ExpressiveSpeech({ status, write }: {
  status: VoiceMediaStatus;
  write: (patch: VoiceMediaPatch) => void;
}) {
  const mode = status.speechMode ?? 'off';
  const [drag, setDrag] = useState<number>();
  const slider = useRef<HTMLInputElement>(null);
  const pending = useRef<number | undefined>(undefined);
  const [error, setError] = useState('');
  const [playing, setPlaying] = useState(false);
  const active = useRef<ReturnType<typeof previewExpression> | null>(null);
  const intensity = drag ?? status.expressionIntensity ?? 70;
  useEffect(() => () => {
    active.current?.stop();
    active.current = null;
  }, []);
  useEffect(() => {
    active.current?.stop();
  }, [status.expressionReady, mode, status.expressionIntensity]);
  const commit = useCallback(() => {
    if (pending.current == null) return;
    write({ expressionIntensity: pending.current });
    pending.current = undefined;
    setDrag(undefined);
  }, [write]);
  useEffect(() => {
    // Native change also covers a drag released beyond the track. Forcing
    // pointer capture on the input can prevent the thumb from moving.
    const input = slider.current;
    input?.addEventListener('change', commit);
    return () => input?.removeEventListener('change', commit);
  }, [commit, mode, status.expressionEngine]);
  const preview = async () => {
    if (active.current) {
      active.current.stop();
      return;
    }
    setError('');
    setPlaying(true);
    try {
      const run = active.current = previewExpression();
      await run.finished;
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Could not play the voice preview.');
    } finally {
      active.current = null;
      setPlaying(false);
    }
  };
  return (
    <section className="vm-expression" aria-label="Speech delivery">
      <label className="vm-subrow">
        <strong>Expressive speech</strong>
        <span className="vm-select-wrap">
          <select className="vm-select" value={mode} onChange={(e) => {
            setError('');
            write({ speechMode: e.currentTarget.value as VoiceMediaStatus['speechMode'] });
          }}>
            <option value="off">Off</option>
            <option value="automatic">Automatic</option>
            <option value="directed">Directed</option>
          </select>
        </span>
      </label>
      <span className="vm-card-subtitle">{help[mode]}</span>
      {mode !== 'off' && <>
        <span className="vm-card-subtitle" role="status">{note(status)}</span>
        {status.expressionEngine !== 'plain' && <label className="vm-subrow">
          <span>Intensity</span>
          <input ref={slider} type="range" min={0} max={100} step={5} value={intensity}
            aria-label="Expression intensity" aria-valuetext={intensity + '%'}
            onChange={(e) => { pending.current = e.currentTarget.valueAsNumber; setDrag(pending.current); }}
            onPointerUp={commit} onPointerCancel={commit} onLostPointerCapture={commit}
            onKeyUp={commit} onBlur={commit} />
          <span>{intensity}%</span>
        </label>}
        {status.expressionReady && <button type="button" className="settings-btn" disabled={!playing && status.saving} onClick={preview}>
          <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true" fill="currentColor">
            {playing ? <rect x="3" y="3" width="10" height="10" /> : <path d="M4 2v12l9-6z" />}
          </svg>
          {playing ? 'Stop preview' : 'Hear example'}
        </button>}
        {error && <span role="alert" className="error">{error}</span>}
      </>}
    </section>
  );
}
