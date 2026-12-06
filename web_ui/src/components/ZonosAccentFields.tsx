// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState } from 'react';
import { previewZonosVoice } from './zonosSpeech';

const accents = { irish: 'Irish', australian: 'Australian' } as const;
type AccentId = keyof typeof accents;
export interface ZonosAccent {
  id: AccentId;
  strength: number;
}

export function ZonosAccentFields({ value, onChange, voiceKey, previewAvailable }: {
  value: ZonosAccent | null;
  onChange: (value: ZonosAccent | null) => void;
  voiceKey?: string;
  previewAvailable?: boolean;
}) {
  const turn = useRef<ReturnType<typeof previewZonosVoice> | null>(null);
  const [playing, setPlaying] = useState(false);
  const [error, setError] = useState('');
  useEffect(() => () => {
    turn.current?.stop();
    turn.current = null;
  }, []);

  const preview = async () => {
    if (turn.current) {
      turn.current.stop();
      return;
    }
    setPlaying(true);
    setError('');
    try {
      const current = turn.current = previewZonosVoice(voiceKey, value);
      try {
        await current.finished;
      } finally {
        if (turn.current === current) turn.current = null;
      }
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Could not play the voice preview.');
    } finally {
      setPlaying(false);
    }
  };

  return (
    <>
      <label>
        ZONOS3 accent
        <select className="voice-select" value={value?.id ?? ''} onChange={(event) => {
          const id = event.target.value as AccentId | '';
          onChange(id ? { id, strength: value?.strength ?? 2 } : null);
        }}>
          <option value="">Off · use the voice’s own accent</option>
          {Object.entries(accents).map(([id, name]) => <option key={id} value={id}>{name}</option>)}
        </select>
      </label>
      {value && <>
        <label>
          Accent strength
          <select className="voice-select" value={value.strength} onChange={(event) => onChange({ ...value, strength: Number(event.target.value) })}>
            {[1.5, 2, 2.5, 3].map((strength) => <option key={strength} value={strength}>{strength.toFixed(1)}×</option>)}
          </select>
        </label>
        <p className="muted small">Higher strengths can change the voice quality. Start at 2.0×.</p>
      </>}
      {previewAvailable && <button type="button" className="settings-btn" onClick={preview}>
        {playing ? 'Stop preview' : 'Preview voice'}
      </button>}
      {error && <p className="error" role="alert">{error}</p>}
    </>
  );
}
