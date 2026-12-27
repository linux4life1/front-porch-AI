// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Voice & Media → Text-to-Speech, the desktop's `VoiceMediaTtsSection`
// (voice_media_tab.dart): the engine's name and "Enabled — Voice: …" /
// "Disabled". The desktop's Configure button (engine + voice setup) stays on
// the desktop (maintainer ruling 2026-11-13); in its place the web keeps the
// switch that turns spoken replies on.

import { ExpressiveSpeech } from './ExpressiveSpeech';
import { ManageVoices } from './ManageVoices';
import { useRef } from 'react';
import type { VoiceMediaPatch, VoiceMediaStatus, ZonosModel } from './useVoiceMediaWire';
import { VoiceMediaCard, VoiceMediaSubRow } from './VoiceMediaCard';
import { IconVolume } from './voiceMediaIcons';
import type { useVoiceCreationStatus } from './voiceCreationApi';

/** `VoiceMediaTtsSection._engineDisplayName`. */
export function ttsEngineName(engine: string | undefined): string {
  switch (engine) {
    case 'zonos3':
      return 'ZONOS3 Mini';
    case 'kokoro':
      return 'Kokoro TTS';
    case 'elevenlabs':
      return 'ElevenLabs';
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
  creatorDownloads,
  refresh,
}: {
  status: VoiceMediaStatus;
  refresh: () => void;
  write: (p: VoiceMediaPatch) => void;
  act: (path: string, failure: string) => void;
  creatorDownloads: ReturnType<typeof useVoiceCreationStatus>;
}) {
  const creator = creatorDownloads.models;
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
      {status.speechMode && <ExpressiveSpeech status={status} write={write} />}
      {creator?.canDownload && <ManageVoices changed={refresh} />}
      {creator?.supported ? (
        <ZonosModelDownload model={creator.renderer}
          onDownload={creator.canDownload ? () => void creatorDownloads.download('zonos3') : undefined}
          onCancel={creator.canDownload ? () => void creatorDownloads.cancelDownload('zonos3') : undefined} />
      ) : status.zonosSupported && status.zonosModel && (
        <ZonosModelDownload model={status.zonosModel} onDownload={creator?.canDownload ? () => act('/api/voice/zonos/install', 'Could not start the ZONOS3 download.') : undefined} />
      )}
      {status.ttsEngine === 'zonos3' && (status.zonosSupported ? (
        <VoiceMediaSubRow label="Default voice" fill>
          <select aria-label="Default ZONOS3 voice" value={status.globalVoice ?? ''}
            onChange={(event) => write({ zonosGlobalVoice: event.target.value })}>
            <option value="">Savannah (default)</option>
            {status.voices?.map((voice) => <option key={voice.id} value={voice.id}>{voice.name}</option>)}
          </select>
        </VoiceMediaSubRow>
      ) : <p className="muted small">The host application bundle does not include ZONOS3.</p>)}
    </VoiceMediaCard>
  );
}


export function ZonosModelDownload({ model, onDownload, onCancel, label = 'ZONOS3' }: {
  model: ZonosModel; onDownload?: () => void; onCancel?: () => void; label?: string;
}) {
  const status = useRef<HTMLParagraphElement>(null);
  const percent = model.progress == null ? null : Math.floor(model.progress * 100);
  const busy = ['checking', 'downloading', 'verifying'].includes(model.phase);
  const descriptions = {
    checking: `Checking ${label} model files…`,
    missing: `${(model.totalBytes / 1024 ** 3).toFixed(1)} GiB download required for ${label} voices.`,
    downloading: `Downloading ${label} model${percent == null ? '' : ` (${percent}%)`}…`,
    verifying: `Verifying ${label} model files…`,
    ready: `${label} model ready`,
    repair: `${label} model ready. Accent files need repair.`,
    failed: `${label} model download or verification failed.`,
  };
  const action = model.phase === 'missing' ? 'Download' : model.phase === 'failed' ? 'Retry download' : model.phase === 'repair' ? 'Repair' : null;
  return (
    <div className="vm-model-download">
      <div className="vm-model-download-header">
        <p ref={status} tabIndex={-1} role="status">{descriptions[model.phase]}</p>
        {action && onDownload && <button type="button" className="settings-btn" onClick={() => { status.current?.focus(); onDownload(); }}>{action}</button>}
        {onCancel && (model.phase === 'downloading' || model.phase === 'verifying') &&
          <button type="button" className="settings-btn" onClick={() => { status.current?.focus(); onCancel(); }}>Cancel download</button>}
      </div>
      {busy && (
        <progress max={1} value={model.phase === 'downloading' ? model.progress ?? undefined : undefined} aria-label={descriptions[model.phase]} />
      )}
      {model.error && <p className="error" role="alert">{model.error}</p>}
    </div>
  );
}
