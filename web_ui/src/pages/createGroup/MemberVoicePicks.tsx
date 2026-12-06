// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { useEffect, useState } from 'react';

import { api } from '../../api/client';
import { ZonosAccentFields, type ZonosAccent } from '../../components/ZonosAccentFields';

interface VoiceStatus {
  globalVoice?: string;
  zonosSupported?: boolean;
  zonosPackPresent?: boolean; zonosSteeringReady?: boolean;
  ttsEngine?: string;
  ttsEnabled?: boolean;
  voices?: { id: string; name: string; gender?: string }[];
}

/** The select's value for "no pick": a member keeps the card's own voice. */
const OWN = '__own__';

export function MemberVoicePicks({
  members,
  voices,
  accents,
  set,
  setAccents,
}: {
  members: { id: string; name: string; ttsVoice?: string; zonosAccent?: ZonosAccent }[];
  voices: Record<string, string>;
  set: (next: Record<string, string>) => void;
  accents: Record<string, ZonosAccent | null>;
  setAccents: (next: Record<string, ZonosAccent | null>) => void;
}) {
  const [status, setStatus] = useState<VoiceStatus | null>(null);
  useEffect(() => {
    api
      .get<VoiceStatus>('/api/voice/status')
      .then(setStatus)
      .catch(() => setStatus(null));
  }, []);

  if (status === null || members.length === 0) return null;
  const list = status.voices ?? [];
  if (list.length === 0 && !status.zonosSupported && !members.some((member) => member.zonosAccent)) {
    return (
      <p className="muted small">
        Enable text-to-speech on the desktop app to pick a voice for each member.
      </p>
    );
  }
  const globalName = status.globalVoice
    ? (list.find((v) => v.id === status.globalVoice)?.name ?? status.globalVoice)
    : null;

  const pick = (id: string, value: string) => {
    const next = { ...voices };
    if (value === OWN) delete next[id];
    else next[id] = value;
    set(next);
  };

  return (
    <div className="cg-field">
      <span className="cg-field-label">Voices</span>
      {members.map((m) => (
        <div key={m.id} className="cg-field" role="group" aria-label={m.name}>
          <span>{m.name}</span>
          <select
            className="voice-select"
            aria-label={`${m.name}'s voice`}
            value={m.id in voices ? voices[m.id] : OWN}
            onChange={(e) => pick(m.id, e.target.value)}
          >
            <option value={OWN}>Their own voice</option>
            <option value="">
              Use the global voice{globalName ? ` (${globalName})` : ' (none picked yet)'}
            </option>
            {list.map((v) => (
              <option key={v.id} value={v.id}>
                {v.gender === 'Male' ? '♂ ' : v.gender === 'Female' ? '♀ ' : '⚬ '}
                {v.name}
              </option>
            ))}
          </select>
          {(status.zonosSupported || m.zonosAccent) && <ZonosAccentFields
            value={m.id in accents ? accents[m.id] : m.zonosAccent ?? null}
            voiceKey={m.id in voices ? voices[m.id] : m.ttsVoice}
            onChange={(accent) => setAccents({ ...accents, [m.id]: accent })}
            steeringReady={status.zonosSteeringReady}
            previewAvailable={status.ttsEngine === 'zonos3' && status.ttsEnabled && status.zonosPackPresent}
          />}
        </div>
      ))}
    </div>
  );
}
