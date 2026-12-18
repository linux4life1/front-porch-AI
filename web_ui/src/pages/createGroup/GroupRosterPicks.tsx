// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useState } from 'react';

import { VoiceReadiness } from '../../components/voiceMedia/VoiceReadiness';
import { api } from '../../api/client';
import { ZonosAccentFields, type ZonosAccent } from '../../components/ZonosAccentFields';

interface VoiceStatus {
  globalVoice?: string;
  zonosSupported?: boolean;
  zonosPackPresent?: boolean;
  zonosSteeringReady?: boolean;
  ttsEngine?: string;
  ttsEnabled?: boolean;
  characterVoices?: { id: string; name: string; gender?: string }[];
}

export function GroupRosterPicks({
  members,
  voices,
  accents,
  startsAway,
  cardStartsAway,
  setVoices,
  setAccents,
  setStartsAway,
}: {
  members: { id: string; name: string; ttsVoice?: string; zonosAccent?: ZonosAccent }[];
  voices: Record<string, string>;
  accents: Record<string, ZonosAccent | null>;
  startsAway: Record<string, boolean>;
  cardStartsAway: Record<string, boolean>;
  setVoices: (next: Record<string, string>) => void;
  setAccents: (next: Record<string, ZonosAccent | null>) => void;
  setStartsAway: (next: Record<string, boolean>) => void;
}) {
  const [status, setStatus] = useState<VoiceStatus | null>(null);
  useEffect(() => {
    api
      .get<VoiceStatus>('/api/voice/status')
      .then(setStatus)
      .catch(() => setStatus(null));
  }, []);

  if (members.length === 0) return null;
  const list = status?.characterVoices ?? [];
  const globalName = status?.globalVoice
    ? (list.find((v) => v.id === status.globalVoice)?.name ?? status.globalVoice)
    : 'none picked yet';
  const showVoices = status && (list.length > 0 || status.zonosSupported || members.some((member) => member.zonosAccent));
  return (
    <div className="cg-field" data-testid="member-starts-away">
      {members.map((member) => {
        const id = member.id;
        const away = startsAway[id];
        const voice = voices[id] ?? member.ttsVoice ?? '';
        return (
          <div key={id} className="cg-field" role="group" aria-label={member.name}>
            <span>{member.name}</span>
            <label className="tool-toggle" data-testid={`starts-away-row-${id}`}>
              <span>
                Starts away{' '}
                <span className="muted small" data-testid={`starts-away-value-${id}`}>
                  {away === undefined ? "their card's own" : away ? 'away in every chat here' : 'present in every chat here'}
                </span>
              </span>
              <input
                type="checkbox"
                data-testid={`starts-away-check-${id}`}
                checked={away ?? cardStartsAway[id] ?? false}
                onChange={(e) => setStartsAway({ ...startsAway, [id]: e.target.checked })}
              />
            </label>
            {showVoices && (
              <select
                className="voice-select"
                aria-label={`${member.name}'s voice`}
                value={voice}
                onChange={(e) => {
                  const next = { ...voices };
                  const selected = e.target.value;
                  if (selected === (member.ttsVoice ?? '')) delete next[id];
                  else next[id] = selected;
                  setVoices(next);
                }}
              >
                <option value="">Use the global voice ({globalName})</option>
                {voice && !list.some((option) => option.id === voice) && (
                  <option value={voice}>{voice.startsWith('zonos-ref-') ? 'Unavailable local voice' : voice + ' — not available on this engine'}</option>
                )}
                {list.map((v) => (
                  <option key={v.id} value={v.id}>
                    {v.gender === 'Male' ? '♂ ' : v.gender === 'Female' ? '♀ ' : '⚬ '}
                    {v.name}
                  </option>
                ))}
              </select>
            )}
            {voice.startsWith('zonos-ref-') && <VoiceReadiness voice={voice} pending={false} showManager={false}
              refresh={() => void api.get<VoiceStatus>('/api/voice/status').then(setStatus).catch(() => setStatus(null))} />}
            {(status?.zonosSupported || member.zonosAccent) && <ZonosAccentFields
              value={id in accents ? accents[id] : member.zonosAccent ?? null}
              voiceKey={voice}
              onChange={(accent) => setAccents({ ...accents, [id]: accent })}
              steeringReady={status?.zonosSteeringReady}
              previewAvailable={status?.ttsEngine === 'zonos3' && status.ttsEnabled && status.zonosPackPresent}
            />}
          </div>
        );
      })}
      {status && !showVoices && <p className="muted small">Enable text-to-speech on the desktop app to pick a voice for each member.</p>}
    </div>
  );
}
