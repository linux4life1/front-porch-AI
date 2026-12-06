// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Voice & Media → Text-to-Speech, the desktop's `_TtsSection`
// (voice_media_tab.dart): the engine's name and "Enabled — Voice: …" /
// "Disabled". The desktop's Configure button (engine + voice setup) stays on
// the desktop (maintainer ruling 2026-11-13); in its place the web keeps the
// switch that turns spoken replies on.

import type { VoiceMediaPatch, VoiceMediaStatus } from './useVoiceMediaWire';
import { VoiceMediaCard, VoiceMediaSubRow } from './VoiceMediaCard';
import { IconVolume } from './voiceMediaIcons';

/** `_TtsSection._engineDisplayName`. */
export function ttsEngineName(engine: string | undefined): string {
  switch (engine) {
    case 'zonos3':
      return 'ZONOS3 Mini';
    case 'kokoro':
      return 'Kokoro TTS';
    case 'openai':
      return 'OpenAI TTS';
    case 'piper':
      return 'Piper TTS';
    default:
      return 'TTS';
  }
}

export function ttsSubtitle(s: VoiceMediaStatus): string {
  if (!s.ttsEnabled) return 'Disabled';
  const key = s.globalVoice ?? '';
  if (!key) return s.ttsEngine === 'zonos3' ? 'Enabled — Voice: Savannah' : 'Enabled — Voice: Not set';
  const match = s.voices?.find((v) => v.id === key);
  return `Enabled — Voice: ${match ? match.name : key}`;
}

export function TtsCard({
  status,
  write,
  act,
}: {
  status: VoiceMediaStatus;
  write: (p: VoiceMediaPatch) => void;
  act: (path: string, failure: string) => void;
}) {
  return (
    <VoiceMediaCard
      heading="Text-to-Speech"
      icon={<IconVolume />}
      title={ttsEngineName(status.ttsEngine)}
      subtitle={ttsSubtitle(status)}
      testid="vm-tts"
      control={
        <input
          type="checkbox"
          className="switch"
          aria-label="Enable text-to-speech"
          checked={status.ttsEnabled}
          onChange={(e) => write({ ttsEnabled: e.target.checked })}
        />
      }
    >
      {(status.zonosSupported || status.ttsEngine === 'zonos3') && (
        <VoiceMediaSubRow label="Use ZONOS3 Mini">
          <input type="checkbox" className="switch" aria-label="Use ZONOS3 Mini"
            checked={status.ttsEngine === 'zonos3'} disabled={!status.zonosSupported && status.ttsEngine !== 'zonos3'}
            onChange={(event) => write({ useZonos: event.target.checked })} />
        </VoiceMediaSubRow>
      )}
      {status.ttsEngine === 'zonos3' && (status.zonosSupported ? <>
        <VoiceMediaSubRow label="ZONOS3 model pack">
          {status.zonosInstalling ? <progress aria-label="Installing ZONOS3 models" max={1} value={status.zonosInstallProgress} /> :
            <button type="button" className="settings-btn" onClick={() => act('/api/voice/zonos/install', 'Could not start ZONOS3 installation.')}>
              {status.zonosPackPresent ? 'Verify models' : 'Install models (1.1 GB)'}
            </button>}
        </VoiceMediaSubRow>
        {status.zonosError && <p className="error" role="alert">{status.zonosError}</p>}
        <VoiceMediaSubRow label="Default voice" fill>
          <select aria-label="Default ZONOS3 voice" value={status.globalVoice ?? ''}
            onChange={(event) => write({ zonosGlobalVoice: event.target.value })}>
            <option value="">Savannah (default)</option>
            {status.voices?.map((voice) => <option key={voice.id} value={voice.id}>{voice.name}</option>)}
          </select>
        </VoiceMediaSubRow>
      </> : <p className="muted small">The host application bundle does not include ZONOS3.</p>)}
    </VoiceMediaCard>
  );
}
