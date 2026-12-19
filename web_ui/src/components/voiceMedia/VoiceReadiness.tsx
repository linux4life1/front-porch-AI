// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { api } from '../../api/client';
import { voiceCreationUrl } from './voiceCreationApi';

import { ManageVoices } from './ManageVoices';
import { TtsCard } from './TtsCard';
import { useVoiceCreationStatus } from './voiceCreationApi';
import type { VoiceStatus } from './useCharacterVoices';
import { useVoiceMediaWire } from './useVoiceMediaWire';

function SpeechSettings({ close }: { close: () => void }) {
  const settings = useVoiceMediaWire();
  const downloads = useVoiceCreationStatus();
  const dialog = useRef<HTMLDialogElement>(null);
  const heading = useId();
  useEffect(() => { dialog.current?.showModal(); }, []);
  return <dialog ref={dialog} className="voice-creator-dialog" aria-labelledby={heading} onClose={close}>
    <header className="voice-creator-heading"><h2 id={heading}>Voice &amp; Media settings</h2></header>
    <div className="voice-creator-body">
      <p>To hear this voice in chat, enable speech and use ZONOS3. Changes apply to all characters on this host. Your card stays unsaved.</p>
      {settings.status ? <TtsCard status={settings.status} refresh={settings.read} write={settings.write} act={settings.act} creatorDownloads={downloads} /> :
        !settings.error && <p role="status">Checking speech settings…</p>}
      {(settings.error || downloads.error) && <p role="alert">{settings.error || downloads.error}</p>}
    </div>
    <footer className="voice-creator-actions">
      <button type="button" className="settings-btn" onClick={() => dialog.current?.close()}>Done</button>
    </footer>
  </dialog>;
}

export function VoiceReadiness({ voice, pending, refresh, onOwner, status, showManager = true }: { status?: VoiceStatus | null; onOwner?: (owner: boolean) => void; voice?: string; pending: boolean; refresh?: () => void; showManager?: boolean }) {
  const [info, setInfo] = useState<{ owner: boolean; warning?: string } | null>(null);
  const [error, setError] = useState('');
  const [revision, setRevision] = useState(0);
  const [settingsOpen, setSettingsOpen] = useState(false);
  useEffect(() => {
    let live = true;
    void api.post<{ owner: boolean; warning?: string }>(voiceCreationUrl + '/check', { id: pending ? '' : voice })
      .then((check) => {
        if (live) { onOwner?.(check.owner); setInfo(check); setError(''); }
      }).catch(() => {
        if (live) { setInfo(null); onOwner?.(false); setError('Could not check the voice library.'); }
      });
    return () => { live = false; };
  }, [voice, pending, revision, onOwner, status]);
  const chat = status?.creatorChatStatus;
  const reload = () => { setRevision((value) => value + 1); refresh?.(); };
  const created = pending || voice?.startsWith('zonos-ref-');
  return <>
    {showManager && info?.owner && <ManageVoices changed={reload} />}
    {showManager && info && !info.owner && <p>Only the host owner can create and manage voices.</p>}
    {created && <div role="status">
      {info?.warning && !pending && <p>{info.warning}</p>}
      {chat && (chat !== 'Ready for chat.' || (info && !info.warning)) && <p>{chat}</p>}
      {info?.owner && chat && chat !== 'Ready for chat.' && <button type="button" className="settings-btn"
        onClick={() => setSettingsOpen(true)}>Voice &amp; Media settings</button>}
      {settingsOpen && <SpeechSettings close={() => { setSettingsOpen(false); reload(); }} />}
    </div>}
    {error && status !== null && <p role="alert">{error} <button type="button" className="settings-btn" onClick={reload}>Retry</button></p>}
  </>;
}
