// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState } from 'react';
import { previewZonosVoice } from './zonosSpeech';

const accents = {
  irish: 'Irish',
  australian: 'Australian',
  american: 'American',
  british: 'British (England)',
  indian: 'Indian English',
  scottish: 'Scottish',
  welsh: 'Welsh',
  hin: 'Hindi-accented English',
  spa: 'Spanish-accented English',
  fra: 'French-accented English',
  por: 'Portuguese-accented English',
  deu: 'German-accented English',
  vie: 'Vietnamese-accented English',
  pol: 'Polish-accented English',
} as const;
type AccentId = keyof typeof accents;
const defaultStrength = (id: AccentId) => ['hin', 'spa', 'fra', 'por', 'deu', 'vie', 'pol'].includes(id) ? 0.5 : 1.5;
export interface ZonosAccent {
  id: AccentId;
  strength: number;
}

export function accentConflict(before: ZonosAccent | null | undefined, requested: ZonosAccent | null, current: ZonosAccent | null | undefined) {
  const matches = (value: ZonosAccent | null | undefined) => value?.id === current?.id && value?.strength === current?.strength;
  return !matches(before) && !matches(requested);
}

export function ZonosAccentFields({ value, onChange, voiceKey, previewAvailable, steeringReady, hasPendingVoice = false }: {
  value: ZonosAccent | null;
  onChange: (value: ZonosAccent | null) => void;
  voiceKey?: string;
  previewAvailable?: boolean;
  hasPendingVoice?: boolean;
  steeringReady?: boolean;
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
        <select aria-label="ZONOS3 accent" className="voice-select" value={value?.id ?? ''} onChange={(event) => {
          const id = event.target.value as AccentId | '';
          if (!id) return onChange(null);
          const strength = value && defaultStrength(value.id) === defaultStrength(id) ? value.strength : defaultStrength(id);
          onChange({ id, strength });
        }}>
          <option value="">Off · use the voice’s own accent</option>
          {Object.entries(accents).map(([id, name]) => <option key={id} value={id}>{name}</option>)}
        </select>
      </label>
      {value && <>
        <label>
          Accent strength
          <select aria-label="Accent strength" className="voice-select" value={value.strength} onChange={(event) => onChange({ ...value, strength: Number(event.target.value) })}>
            <option value={0.5}>0.5×</option>
            <option value={1}>1.0×</option>
            <option value={1.5}>1.5×</option>
            <option value={2}>2.0×</option>
            <optgroup label="Advanced">
              <option value={2.5}>2.5×</option>
              <option value={3}>3.0×</option>
            </optgroup>
          </select>
        </label>
        <p className="muted small">Accent effects vary by voice. If speech cuts out or sounds distorted, lower the strength or choose Off.</p>
      </>}
      {previewAvailable ? <button type="button" className="settings-btn" onClick={preview}>
        {playing ? 'Stop preview' : (hasPendingVoice ? 'Preview current voice' : 'Preview voice')}
      </button> : <p className="muted small">Enable ZONOS3 and download its model in Voice & Media to hear a preview.</p>}
      {previewAvailable && steeringReady === false && <p className="muted small">Accent steering is unavailable. Repair the ZONOS3 model in Voice & Media.</p>}
      {error && <p className="error" role="alert">{error}</p>}
    </>
  );
}
