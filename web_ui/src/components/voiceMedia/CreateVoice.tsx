// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { api } from '../../api/client';
import type { ZonosAccent } from '../ZonosAccentFields';
import { ZonosModelDownload } from './TtsCard';
import { discardVoiceDraft, sampleScript, useVoiceCreationStatus, voiceCreationUrl, voiceDesigners, voiceDraftId } from './voiceCreationApi';
import type { PendingVoice, VoiceDesigner } from './voiceCreationApi';

type Take = { id: string; provider: VoiceDesigner };

export function CreateVoiceButton({
  target, accent, pending, onChange, onUseRecovered, saveAction = 'Save', voiceFor,
}: {
  target: string; accent: ZonosAccent | null; pending: PendingVoice | null;
  onChange: (value: PendingVoice | null, alreadyReleased?: boolean) => void; onUseRecovered?: () => void; saveAction?: string; voiceFor?: string;
}) {
  const [open, setOpen] = useState(false);
  const [clearing, setClearing] = useState(false);
  const [clearError, setClearError] = useState('');
  const button = useRef<HTMLButtonElement>(null);
  const clearButton = useRef<HTMLButtonElement>(null);
  const focusAfterClear = useRef<'opener' | 'clear' | null>(null);
  useEffect(() => {
    if (clearing || !focusAfterClear.current) return;
    const target = focusAfterClear.current === 'opener' ? button.current : clearButton.current;
    focusAfterClear.current = null;
    target?.focus();
  }, [clearing]);
  const clear = async (voice: PendingVoice) => {
    setClearing(true);
    setClearError('');
    try {
      await api.post(`${voiceCreationUrl}/discard`, { target: voice.target, draft: voice.draft, take: voice.take });
      focusAfterClear.current = 'opener';
      onChange(null, true);
    } catch (error) {
      focusAfterClear.current = 'clear';
      setClearError(error instanceof Error ? error.message : 'Could not clear the voice. Try again.');
    } finally {
      setClearing(false);
    }
  };
  return (
    <>
      <button className="settings-btn voice-creator-action" type="button" ref={button} onClick={() => setOpen(true)} disabled={clearing}>Create voice</button>
      {pending && (
        <div className="voice-creator-pending">
          <div role="status">
            <div>{pending.name} · {onUseRecovered ? 'Recovered voice' : 'Pending save'}</div>
            {pending.restored && <div>Re-enter any unsaved card edits before saving.</div>}
          </div>
          {onUseRecovered && <button type="button" className="settings-btn" disabled={clearing} onClick={() => { button.current?.focus(); onUseRecovered(); }}>Use recovered voice</button>}
          <button type="button" className="settings-btn" ref={clearButton} disabled={clearing} onClick={() => void clear(pending)}>Clear</button>
          {clearError && <p role="alert">{clearError}</p>}
        </div>
      )}
      {open && <CreateVoiceDialog target={target} accent={accent} saveAction={saveAction} voiceFor={voiceFor} close={(value) => {
        if (value) onChange(value);
        setOpen(false);
        button.current?.focus();
      }} />}
    </>
  );
}

function CreateVoiceDialog({ target, accent, close, saveAction, voiceFor }: {
  target: string; accent: ZonosAccent | null; close: (value?: PendingVoice) => void; saveAction: string; voiceFor?: string;
}) {
  const titleId = useId();
  const dialog = useRef<HTMLDialogElement>(null);
  const title = useRef<HTMLHeadingElement>(null);
  const audio = useRef<HTMLAudioElement>(null);
  const playbackStart = useRef<HTMLButtonElement | null>(null);
  const playbackStop = useRef<HTMLButtonElement>(null);
  const operationStart = useRef<HTMLButtonElement | null>(null);
  const operationStatus = useRef<HTMLDivElement>(null);
  const restoreAfterCancel = useRef(false);
  const objectUrl = useRef<string | null>(null);
  const prepared = useRef<{ take: string; dialogue: boolean } | null>(null);
  const [id] = useState(voiceDraftId);
  const lifetime = useRef({ epoch: 0 });
  const accepted = useRef(false);
  const [provider, setProvider] = useState<VoiceDesigner | null>(null);
  const [takes, setTakes] = useState<Take[]>([]);
  const [selected, setSelected] = useState('');
  const [description, setDescription] = useState('');
  const [name, setName] = useState('');
  const [nameTooLong, setNameTooLong] = useState(false);
  const [playing, setPlaying] = useState(false);
  const [auditioned, setAuditioned] = useState<string[]>([]);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const [operation, setOperation] = useState<string | null>(null);
  const [queuedTake, setQueuedTake] = useState<string | null>(null);
  const { models, download, cancelDownload, error: downloadError } = useVoiceCreationStatus();
  const active = provider ?? (Object.keys(voiceDesigners) as VoiceDesigner[]).find((key) => models?.providers[key]?.phase === 'ready');
  const activeModel = active ? models?.providers[active] : undefined;
  const rendererReady = models?.renderer.phase === 'ready' || models?.renderer.phase === 'repair';

  useEffect(() => {
    if (operation || !restoreAfterCancel.current) return;
    restoreAfterCancel.current = false;
    const start = operationStart.current;
    (start?.isConnected && !start.disabled ? start : title.current)?.focus();
  }, [operation]);

  useEffect(() => {
    dialog.current?.showModal();
    title.current?.focus();
    const player = audio.current;
    const request = lifetime.current;
    return () => {
      request.epoch++;
      player?.pause();
      if (objectUrl.current) URL.revokeObjectURL(objectUrl.current);
      if (!accepted.current) void discardVoiceDraft({ target, draft: id });
    };
  }, [id, target]);

  useEffect(() => {
    if (!operation) return;
    let active = true;
    let timer: number | undefined;
    const poll = async () => {
      try {
        const state = await api.post<{ phase: string | null }>(`${voiceCreationUrl}/operation`, { target, draft: id, take: operation });
        if (active) setQueuedTake(state.phase === 'queued' ? operation : null);
      } catch {
        if (active) setQueuedTake(null);
      } finally {
        if (active) timer = window.setTimeout(poll, 800);
      }
    };
    timer = window.setTimeout(poll, 300);
    return () => { active = false; window.clearTimeout(timer); };
  }, [id, operation, target]);

  const stop = () => {
    const player = audio.current;
    if (player) {
      player.pause();
      player.removeAttribute('src');
      player.load();
    }
    if (objectUrl.current) URL.revokeObjectURL(objectUrl.current);
    objectUrl.current = null;
    prepared.current = null;
    setPlaying(false);
  };

  const finishPlayback = (failed: boolean) => {
    if (!playing) return;
    if (document.activeElement === playbackStop.current) playbackStart.current?.focus();
    setPlaying(false);
    setStatus(failed ? '' : 'Playback finished.');
    if (failed) setError('Could not play this take. Try again.');
  };

  const stopPlayback = () => {
    playbackStart.current?.focus();
    stop();
    setStatus('Playback stopped.');
  };

  const run = async (take: string, label: string, action: (current: () => boolean) => Promise<void>) => {
    if (operation) return;
    operationStatus.current?.focus();
    const revision = ++lifetime.current.epoch;
    const current = () => lifetime.current.epoch === revision;
    setOperation(take);
    setStatus(label);
    setError('');
    try {
      await action(current);
    } catch (e) {
      if (current()) {
        setStatus('');
        setError(e instanceof Error ? e.message : 'Could not finish this voice request. Try again.');
      }
    } finally {
      if (current()) setOperation(null);
    }
  };

  const generate = async (control: HTMLButtonElement) => {
    if (!active) return;
    operationStart.current = control;
    stop();
    const take = voiceDraftId();
    await run(take, 'Generating voice…', async (current) => {
      await api.post(`${voiceCreationUrl}/generate`, { target, draft: id, take, description, provider: active, retain: selected || null }, { timeoutMs: 70_000 });
      if (!current()) return;
      const retained = takes.find((old) => old.id === selected) ?? takes[takes.length - 1];
      setTakes(retained ? [retained, { id: take, provider: active }] : [{ id: take, provider: active }]);
      setSelected(take);
      setStatus('Take ready.');
    });
  };

  const play = async (dialogue: boolean, control: HTMLButtonElement) => {
    const player = audio.current;
    if (!selected || !player) return;
    const cached = prepared.current?.take === selected && prepared.current.dialogue === dialogue;
    playbackStart.current = control;
    operationStart.current = control;
    if (!cached) stop();
    await run(selected, dialogue ? 'Preparing dialogue…' : 'Preparing sample…', async (current) => {
      if (!cached) {
        const blob = await api.postForBlob(`${voiceCreationUrl}/${dialogue ? 'dialogue' : 'sample'}`, {
          target, draft: id, take: selected, ...(dialogue ? { zonosAccent: accent } : {}),
        });
        if (!current()) return;
        const url = URL.createObjectURL(blob);
        objectUrl.current = url;
        prepared.current = { take: selected, dialogue };
        player.src = url;
      }
      try {
        await player.play();
      } catch (reason) {
        if (!current()) return;
        if (reason instanceof DOMException && reason.name === 'NotAllowedError') {
          setStatus(dialogue ? 'Dialogue ready. Tap Hear in dialogue again to play.' : 'Sample ready. Tap Play sample again to play.');
          return;
        }
        throw reason;
      }
      if (!current()) return;
      if (dialogue) setAuditioned((ids) => ids.includes(selected) ? ids : [...ids, selected]);
      setPlaying(true);
      setStatus(dialogue ? 'Playing dialogue.' : 'Playing sample.');
    });
  };

  const cancel = async () => {
    const take = operation;
    if (!take) return;
    restoreAfterCancel.current = true;
    operationStatus.current?.focus();
    const revision = ++lifetime.current.epoch;
    setStatus('Stopping…');
    setError('');
    stop();
    try {
      await api.post(`${voiceCreationUrl}/cancel`, { target, draft: id, take });
      if (lifetime.current.epoch === revision) setStatus('Voice creation stopped.');
    } catch (e) {
      if (lifetime.current.epoch === revision) {
        setStatus('');
        setError(e instanceof Error ? e.message : 'Could not stop this request.');
      }
    } finally {
      if (lifetime.current.epoch === revision) setOperation(null);
    }
  };

  const finish = (value?: PendingVoice) => {
    dialog.current?.close();
    close(value);
  };
  const canUse = !operation && name.trim().length > 0 && auditioned.includes(selected);
  return (
    <dialog ref={dialog} className="voice-creator-dialog" aria-labelledby={titleId}
      onCancel={(event) => {
        event.preventDefault();
        finish();
      }}
      onKeyDown={(event) => {
        if (event.key !== 'Tab' || event.altKey || event.ctrlKey || event.metaKey) return;
        const controls = Array.from(event.currentTarget.querySelectorAll<HTMLElement>(
          'button:enabled, input:enabled, select:enabled, textarea:enabled, summary, a[href]',
        )).filter((control) => control.tabIndex >= 0 && control.getClientRects().length > 0);
        const first = controls[0];
        const last = controls[controls.length - 1];
        const focused = document.activeElement;
        if (event.shiftKey && (focused === first || focused === title.current)) {
          event.preventDefault();
          last?.focus();
        } else if (!event.shiftKey && focused === last) {
          event.preventDefault();
          first?.focus();
        }
      }}>
      <header className="voice-creator-heading">
        <h2 id={titleId} ref={title} tabIndex={-1}>{voiceFor ? `Create voice for ${voiceFor}` : 'Create voice'}</h2>
        <button className="settings-btn" type="button" aria-label="Close" onClick={() => finish()}>×</button>
      </header>
      <div className="voice-creator-body">
        <audio ref={audio} onEnded={() => finishPlayback(false)} onError={() => finishPlayback(true)} />
        {models?.supported == null ? (
          <p role="status">Checking voice creation on this host…</p>
        ) : !models.supported ? (
          <p>Voice creation is unavailable on this host.</p>
        ) : (
          <>
            <div className="voice-creator-panels">
            <section className="voice-creator-panel" aria-label="Describe the voice">
            <h3>Describe the voice</h3>
            <label>Voice generator
              <select value={active ?? ''} disabled={!!operation} onChange={(event) => setProvider(event.target.value as VoiceDesigner)}>
                <option value="" disabled>Select a voice generator</option>
                {Object.entries(voiceDesigners).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
              </select>
            </label>
            {active && activeModel && <ZonosModelDownload model={activeModel} label={voiceDesigners[active]}
              onDownload={models.canDownload ? () => void download(active) : undefined}
              onCancel={models.canDownload ? () => void cancelDownload(active) : undefined} />}
            <label>Voice description
              <textarea value={description} rows={3} onChange={(event) => setDescription(event.target.value)}
                placeholder="A soft alto with clear diction and a measured pace" />
            </label>
            <details><summary>Sample script · English</summary><p>{sampleScript}</p></details>
            <div className="voice-creator-actions">
              <button type="button" className="settings-btn" disabled={!!operation || activeModel?.phase !== 'ready' ||
                !description.trim() || new TextEncoder().encode(description.trim()).length > 1024} onClick={(event) => void generate(event.currentTarget)}>
                {takes.length === 0 ? 'Generate voice' : 'Generate another'}
              </button>
              {operation && <button type="button" className="settings-btn" disabled={status === 'Stopping…'} onClick={() => void cancel()}>Stop</button>}
            </div>
            </section>
            <section className="voice-creator-panel" aria-label="Audition takes">
            <h3>Audition takes</h3>
            {models.renderer.phase === 'ready'
              ? <div>ZONOS3 model ready</div>
              : <ZonosModelDownload model={models.renderer}
                onDownload={models.canDownload ? () => void download('zonos3') : undefined}
                onCancel={models.canDownload ? () => void cancelDownload('zonos3') : undefined} />}
            {takes.length > 0 ? (
              <>
                <fieldset>
                  <legend>Takes</legend>
                  {takes.map((take, index) => (
                    <label key={take.id} className="voice-creator-take">
                      <input type="radio" name={id} value={take.id} checked={take.id === selected} disabled={!!operation}
                        onChange={() => { stop(); setSelected(take.id); }} />
                      Take {index + 1} · {voiceDesigners[take.provider]}
                    </label>
                  ))}
                </fieldset>
                <div className="voice-creator-actions">
                  <button type="button" className="settings-btn" disabled={!!operation} onClick={(event) => void play(false, event.currentTarget)}>Play sample</button>
                  <button type="button" className="settings-btn" disabled={!!operation || !rendererReady}
                    onClick={(event) => void play(true, event.currentTarget)}>Hear in dialogue</button>
                </div>
                <div>{accent && models.renderer.phase === 'repair'
                  ? 'Dialogue uses the voice’s own accent until the accent files are repaired.'
                  : 'Dialogue uses this card’s ZONOS3 accent setting.'}</div>
                <label>Voice name<input value={name} onChange={(event) => {
                  const value = event.target.value;
                  const tooLong = Array.from(value).length > 80;
                  setNameTooLong(tooLong);
                  if (!tooLong) setName(value);
                }} /></label>
                <p className="muted small" role={nameTooLong ? 'alert' : undefined}>Use up to 80 characters.</p>
              </>
            ) : <p>Generate a take to hear it here.</p>}
            </section>
            </div>
            {!models.canDownload && <p>Ask the host owner to download missing voice models.</p>}
            <div ref={operationStatus} tabIndex={-1} role="status">
              {operation && queuedTake === operation && status !== 'Stopping…' ? 'Waiting for the current voice request…' : status}
            </div>
            {(error || downloadError) && <p className="error" role="alert">{error || downloadError}</p>}
          </>
        )}
      </div>
      <footer className="voice-creator-actions">
        {models?.supported && <span className="voice-creator-save-note">Applies when you choose {saveAction}.</span>}
        {playing && !operation && <button ref={playbackStop} type="button" className="settings-btn" onClick={stopPlayback}>Stop</button>}
        <button type="button" className="settings-btn" onClick={() => finish()}>Cancel</button>
        <button type="button" className="settings-btn" disabled={!canUse} onClick={() => {
          accepted.current = true;
          finish({ target, draft: id, take: selected, name: name.trim() });
        }}>Use this voice</button>
      </footer>
    </dialog>
  );
}

export function VoiceDesignerDownloads({ downloads }: { downloads: ReturnType<typeof useVoiceCreationStatus> }) {
  const { models, download, cancelDownload, error } = downloads;
  if (!models?.supported) return null;
  return (
    <section aria-label="Voice generators">
      <h3>Voice generators</h3>
      {(Object.keys(voiceDesigners) as VoiceDesigner[]).map((provider) => {
        const model = models.providers[provider];
        return model && <ZonosModelDownload key={provider} label={voiceDesigners[provider]} model={model}
          onDownload={models.canDownload ? () => void download(provider) : undefined}
          onCancel={models.canDownload ? () => void cancelDownload(provider) : undefined} />;
      })}
      {error && <p className="error" role="alert">{error}</p>}
    </section>
  );
}
