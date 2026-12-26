// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { isVoicePlaying, waitForVoiceIdle } from '../voiceActivity';
import { api } from '../../api/client';
import type { ZonosAccent } from '../ZonosAccentFields';
import { ManageVoices } from './ManageVoices';
import type { VoiceStatus } from './useCharacterVoices';
import { VoiceReadiness } from './VoiceReadiness';
import { ZonosModelDownload } from './TtsCard';
import { discardVoiceDraft, sampleScript, useVoiceCreationStatus, voiceNameProblem, voiceCreationUrl, voiceDesigners, voiceDraftId } from './voiceCreationApi';
import type { PendingVoice, VoiceDesigner } from './voiceCreationApi';

type Take = { number: number; id: string; provider: VoiceDesigner; description: string };

export function CreateVoiceButton({
  target, accent, pending, onChange, onUseRecovered, saveAction = 'Save', characterName, roleSuffix = '', previous, previousLabel, refresh, voiceStatus,
}: {
  target: string; accent: ZonosAccent | null; pending: PendingVoice | null;
  onChange: (value: PendingVoice | null) => Promise<boolean>; onUseRecovered?: () => void; saveAction?: string; characterName?: string; roleSuffix?: string;
  previous?: string; previousLabel?: string; refresh?: () => void; voiceStatus?: VoiceStatus | null;
}) {
  const name = characterName?.trim() || 'New character';
  const builtIn = previous === 'savannah' ? 'Savannah' : previous === 'wyatt' ? 'Wyatt' : undefined;
  const undoLabel = previousLabel && previousLabel !== previous ? previousLabel : builtIn || (previous ? 'the previous voice' : 'the global voice');
  const [owner, setOwner] = useState<boolean>();
  const [open, setOpen] = useState(false);
  const [clearState, setClearState] = useState<'idle' | 'clearing' | 'opener' | 'clear'>('idle');
  const clearing = clearState === 'clearing';
  const button = useRef<HTMLButtonElement>(null);
  const clearButton = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    if (clearState === 'opener') button.current?.focus();
    if (clearState === 'clear') clearButton.current?.focus();
  }, [clearState]);
  const clear = async () => {
    setClearState('clearing');
    const cleared = await onChange(null).catch(() => false);
    setClearState(cleared ? 'opener' : 'clear');
  };
  return (
    <>
      <button className="settings-btn voice-creator-action" type="button" ref={button} onClick={() => setOpen(true)} disabled={clearing || !owner}>{pending && !onUseRecovered ? 'Change voice' : 'Create voice'}</button>
      <VoiceReadiness status={voiceStatus} onOwner={setOwner} voice={previous} pending={!!pending && !onUseRecovered} refresh={refresh} />
      {pending && (
        <div className="voice-creator-pending">
          <div role="status">
            <div>{pending.name} · {onUseRecovered ? 'Recovered voice' : 'Pending save'}</div>
            {!onUseRecovered && <small>Undo restores {undoLabel}. {saveAction} adds this voice to the shared library.</small>}
            {pending.restored && <div>Re-enter any unsaved card edits before saving.</div>}
          </div>
          {onUseRecovered && <button type="button" className="settings-btn" disabled={clearing} onClick={() => { button.current?.focus(); onUseRecovered(); }}>Use recovered voice</button>}
          <button type="button" className="settings-btn" ref={clearButton} disabled={clearing} onClick={() => void clear()}>{onUseRecovered ? 'Discard' : 'Undo'}</button>
        </div>
      )}
      {open && <CreateVoiceDialog refresh={refresh} previous={onUseRecovered ? null : pending} recovered={pending?.restored ? pending : null} target={target} accent={accent} saveAction={saveAction} voiceFor={name + roleSuffix} characterName={characterName?.trim() ?? ''} close={(value) => {
        setOpen(false);
        refresh?.();
        if (!value) {
          button.current?.focus();
          return;
        }
        void onChange(value).finally(() => requestAnimationFrame(() => button.current?.focus()));
      }} />}
    </>
  );
}

function CreateVoiceDialog({ previous, recovered, refresh, target, accent, close, saveAction, voiceFor, characterName }: {
  refresh?: () => void;
  recovered: PendingVoice | null;
  target: string; accent: ZonosAccent | null; previous: PendingVoice | null; close: (value?: PendingVoice) => void; saveAction: string; voiceFor: string; characterName: string;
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
  const waiting = useRef<AbortController | null>(null);
  const lifetime = useRef({ epoch: 0, requestedTake: false });
  const accepted = useRef(false);
  const [provider, setProvider] = useState<VoiceDesigner | null>(null);
  const [takes, setTakes] = useState<Take[]>([]);
  const [selected, setSelected] = useState('');
  const [description, setDescription] = useState(previous?.description ?? '');
  const serial = useRef(0);
  const generating = useRef<Take | null>(null);
  const tooLong = new TextEncoder().encode(description.trim()).length > 1024;
  const lengthError = useId();
  const [name, setName] = useState(previous?.name ?? Array.from(characterName).slice(0, 80).join(''));
  const [replaceDraft, setReplaceDraft] = useState('');
  const keepRecovery = !!recovered && replaceDraft !== recovered.draft;
  const nameHint = useId();
  const [managed, setManaged] = useState(false);
  const [playing, setPlaying] = useState(false);
  const [auditioned, setAuditioned] = useState<string[]>([]);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const [operation, setOperation] = useState<string | null>(null);
  const [queuedTake, setQueuedTake] = useState<string | null>(null);
  const { models, setup, retry, error: downloadError } = useVoiceCreationStatus();
  const runningSetup = models?.setupProvider;
  useEffect(() => {
    if (runningSetup) setProvider(runningSetup);
  }, [runningSetup]);
  const designers = Object.keys(voiceDesigners) as VoiceDesigner[];
  const discovering = !runningSetup && !provider && designers.some((key) => {
    const phase = models?.providers[key]?.phase;
    return !phase || phase === 'checking';
  });
  const active = runningSetup ?? provider ?? designers.find((key) => models?.providers[key]?.phase === 'ready') ?? 'qwen';
  const activeModel = active ? models?.providers[active] : undefined;
  const rendererReady = models?.renderer.phase === 'ready' || models?.renderer.phase === 'repair';

  const replace = takes.length === 2 ? takes.find((take) => take.id !== selected)?.number : undefined;
  const needDesigner = activeModel?.phase !== 'ready';
  const missing = [needDesigner && voiceDesigners[active], !rendererReady && 'ZONOS3'].filter(Boolean);
  const bytes = (needDesigner ? activeModel?.totalBytes ?? 0 : 0) + (rendererReady ? 0 : models?.renderer.totalBytes ?? 0);
  const progress = needDesigner ? activeModel?.progress : models?.renderer.progress;
  const problem = (models?.setupErrorProvider === active && models.setupError) || activeModel?.error || models?.renderer.error;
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
      waiting.current?.abort();
      player?.pause();
      if (objectUrl.current) URL.revokeObjectURL(objectUrl.current);
      if (request.requestedTake && !accepted.current) void discardVoiceDraft({ target, draft: id });
    };
  }, [id, target]);

  useEffect(() => {
    if (!operation) return;
    let active = true;
    let timer: number | undefined;
    const poll = async () => {
      try {
        if (waiting.current) return;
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

  const run = async (operationId: string, label: string, action: (current: () => boolean) => Promise<void>, take = operationId) => {
    if (operation) return;
    operationStatus.current?.focus();
    const revision = ++lifetime.current.epoch;
    const current = () => lifetime.current.epoch === revision;
    setOperation(operationId);
    setStatus(label);
    setError('');
    try {
      if (target === 'cast' && isVoicePlaying()) {
        const ticket = waiting.current = new AbortController();
        setStatus('Waiting for playback to finish…');
        try {
          await waitForVoiceIdle(ticket.signal);
        } finally {
          if (waiting.current === ticket) waiting.current = null;
        }
        if (!current()) return;
        setStatus(label);
      }
      await action(current);
    } catch (e) {
      if (current()) {
        setStatus('');
        if (e instanceof Error && /expired/.test(e.message)) {
          stop();
          const remaining = /this take has expired/i.test(e.message) ? takes.filter((item) => item.id !== take) : [];
          setTakes(remaining);
          setSelected(remaining[0]?.id ?? '');
          setAuditioned((ids) => ids.filter((id) => remaining.some((item) => item.id === id)));
        }
        setError(e instanceof Error ? e.message : 'Could not finish this voice request. Try again.');
      }
    } finally {
      if (current()) setOperation(null);
    }
  };

  // The host can publish a replacement just before Stop arrives. Reconcile
  // both responses against its surviving IDs without losing the chosen take.
  const reconcile = (ids: string[], preferred: string) => {
    const next = generating.current;
    const remaining = takes.filter((item) => ids.includes(item.id));
    if (next && ids.includes(next.id)) {
      serial.current = next.number;
      remaining.push(next);
    }
    setTakes(remaining);
    setAuditioned((heard) => heard.filter((id) => ids.includes(id)));
    setSelected(remaining.find((item) => item.id === preferred)?.id ?? remaining[0]?.id ?? '');
  };

  const generate = async (control: HTMLButtonElement) => {
    if (!active) return;
    operationStart.current = control;
    stop();
    const take = voiceDraftId();
    await run(take, 'Generating voice…', async (current) => {
      lifetime.current.requestedTake = true;
      generating.current = { id: take, provider: active, description, number: serial.current + 1 };
      const result = await api.post<{ takes: string[] }>(`${voiceCreationUrl}/generate`, { target, draft: id, take, description, provider: active, retain: selected || null }, { timeoutMs: 300_000 });
      if (!current()) return;
      reconcile(result.takes, take);
      generating.current = null;
      setStatus('Take ' + serial.current + ' selected.');
    });
  };

  const play = async (dialogue: boolean, control: HTMLButtonElement) => {
    const player = audio.current;
    if (!selected || !player) return;
    generating.current = null;
    const cached = prepared.current?.take === selected && prepared.current.dialogue === dialogue;
    playbackStart.current = control;
    operationStart.current = control;
    if (!cached) stop();
    const preview = dialogue ? voiceDraftId() : undefined;
    await run(preview ?? selected, dialogue ? 'Preparing dialogue…' : 'Preparing sample…', async (current) => {
      if (!cached) {
        const blob = await api.postForBlob(`${voiceCreationUrl}/${dialogue ? 'dialogue' : 'sample'}`, {
          target, draft: id, take: selected, ...(dialogue ? { zonosAccent: accent, preview } : {}),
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
          setStatus(dialogue ? 'Dialogue ready. Tap Hear in dialogue again to play.' : 'Sample ready. Tap Play original sample again to play.');
          return;
        }
        throw reason;
      }
      if (!current()) return;
      if (dialogue) setAuditioned((ids) => ids.includes(selected) ? ids : [...ids, selected]);
      setPlaying(true);
      setStatus(dialogue ? 'Playing dialogue.' : 'Playing sample.');
    }, selected);
  };

  const cancel = async () => {
    const take = operation;
    if (!take) return;
    restoreAfterCancel.current = true;
    operationStatus.current?.focus();
    const revision = ++lifetime.current.epoch;
    if (waiting.current) {
      waiting.current.abort();
      waiting.current = null;
      setStatus('Voice creation stopped.');
      setOperation(null);
      return;
    }
    setStatus('Stopping…');
    setError('');
    stop();
    try {
      const result = await api.post<{ takes: string[] }>(`${voiceCreationUrl}/cancel`, { target, draft: id, take });
      if (lifetime.current.epoch === revision) {
        const finished = generating.current && result.takes.includes(take);
        reconcile(result.takes, selected);
        generating.current = null;
        setStatus(finished ? 'Take ' + serial.current + ' finished before Stop.' : 'Voice creation stopped.');
      }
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
  const nameProblem = voiceNameProblem(name);
  const canUse = !operation && !keepRecovery && !nameProblem && auditioned.includes(selected);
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
        <h2 id={titleId} ref={title} tabIndex={-1}>Create voice</h2>
        <button className="settings-btn" type="button" aria-label="Close" onClick={() => finish()}>×</button>
      </header>
      <div className="voice-creator-body">
        <audio ref={audio} onEnded={() => finishPlayback(false)} onError={() => finishPlayback(true)} />
        {models?.supported == null ? (
          <p role="status">{downloadError || 'Checking voice creation on this host…'}</p>
        ) : !models.canDownload ? (
          <p>Only the host owner can create voices. Choose a saved voice in the editor.</p>
        ) : !models.supported ? (
          <p>Voice creation is unavailable on this host. <button type="button" className="settings-btn" onClick={retry}>Retry</button></p>
        ) : (
          <>
            {voiceFor && <strong>For {voiceFor}</strong>}
            <small>Saved voices are shared on the host computer. Card exports don’t include the recording.</small>
            <div className="voice-creator-panels">
            <section className="voice-creator-panel" aria-label="Describe the voice">
            <h3>Describe the voice</h3>
            <label>Voice description
              <textarea aria-invalid={tooLong} aria-describedby={tooLong ? lengthError : undefined} value={description} rows={3} onChange={(event) => setDescription(event.target.value)}
                placeholder="A soft alto with clear diction and a measured pace" />
            </label>
            {tooLong && <p id={lengthError} className="error" role="alert">Shorten the description to 1,024 UTF-8 bytes or fewer.</p>}
            {discovering ? <p role="status">Checking installed voice generators…</p> : <>
            <label>Change generator
              <select value={active} disabled={!!operation || models.settingUp} onChange={(event) => setProvider(event.target.value as VoiceDesigner)}>
                {Object.entries(voiceDesigners).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
              </select>
            </label>
            <small>{voiceDesigners[active]} creates the sample. ZONOS3 plays dialogue. Allow {activeModel?.memoryGiB ?? (active === 'qwen' ? 7 : 11)} GiB free memory.</small>
            {models.settingUp ? <>
              <progress value={progress ?? undefined} max={1} aria-label="Model setup" />
              <span role="status">Setting up {missing[0] || 'voice models'}{progress == null ? '…' : ' · ' + Math.round(progress * 100) + '%'}</span>
              <button type="button" className="settings-btn" onClick={() => void setup(active, true)}>Cancel download</button>
            </> : !!missing.length ? <>
              {problem && <p role="alert">{problem}</p>}
              <button type="button" className="settings-btn primary" disabled={!activeModel || activeModel.phase === 'checking' || models.renderer.phase === 'checking'}
                onClick={() => void setup(active)}>{problem ? 'Retry' : 'Download'} {missing.join(' and ')} · {(bytes / 2 ** 30).toFixed(2)} GiB</button>
            </> : <small>Both models ready.</small>}
            </>}
            {models.libraryFull && <p>All 64 slots are full. {models.reservedSlots
              ? models.reservedSlots + ' reserved for pending saves. Finish or clear a pending save, or wait up to 30 minutes.'
              : 'Delete an unused voice to continue.'}</p>}
            {(models.libraryFull || managed) && <ManageVoices changed={() => { setManaged(true); retry(); refresh?.(); }} />}
            <details><summary>Sample script · English</summary><p>{sampleScript}</p></details>
            <div className="voice-creator-actions">
              <button type="button" className={takes.length === 0 && !missing.length ? 'settings-btn primary' : 'settings-btn'} disabled={!!operation || discovering || models.libraryFull || needDesigner || !rendererReady ||
                !description.trim() || tooLong} onClick={(event) => void generate(event.currentTarget)}>
                {replace ? 'Replace take ' + replace : takes.length === 0 ? 'Generate voice' : 'Generate another'}
              </button>
              {operation && <button type="button" className="settings-btn" disabled={status === 'Stopping…'} onClick={() => void cancel()}>Stop</button>}
            </div>
            </section>
            <section className="voice-creator-panel" aria-label="Audition takes">
            <h3>Audition takes</h3>
            {!takes.length && <p>Listen in dialogue before choosing a voice. The original sample is optional.</p>}
            {takes.length > 0 ? (
              <>
                <fieldset>
                  <legend>Takes</legend>
                  {takes.map((take) => (
                    <label key={take.id} className="voice-creator-take">
                      <input type="radio" name={id} value={take.id} checked={take.id === selected} disabled={!!operation}
                        onChange={() => { stop(); setSelected(take.id); setStatus('Take ' + take.number + ' selected.'); }} />
                      Take {take.number} · {voiceDesigners[take.provider]}
                    </label>
                  ))}
                </fieldset>
                <p className="voice-take-description">Selected description · {takes.find((take) => take.id === selected)?.description}</p>
                <div className="voice-creator-actions">
                  <button type="button" className={auditioned.includes(selected) ? 'settings-btn' : 'settings-btn primary'} disabled={!!operation || !rendererReady}
                    onClick={(event) => void play(true, event.currentTarget)}>Hear in dialogue</button>
                  <button type="button" className="settings-btn" disabled={!!operation} onClick={(event) => void play(false, event.currentTarget)}>Play original sample</button>
                </div>
                <div>{accent && models.renderer.phase === 'repair'
                  ? 'Dialogue uses the voice’s own accent until the accent files are repaired.'
                  : 'Dialogue uses this card’s ZONOS3 accent setting.'}</div>
                {recovered && <label className="voice-creator-take">
                  <input type="checkbox" checked={!keepRecovery} onChange={(event) => setReplaceDraft(event.target.checked ? recovered.draft : '')} />
                  Replace the recovered voice “{recovered.name}” when I choose Use this voice. Undo won’t restore it.
                </label>}
                <label>Voice name<input aria-invalid={!!nameProblem} aria-describedby={nameHint} value={name}
                  onChange={(event) => setName(event.target.value)} /></label>
                <p id={nameHint} className="muted small" role={nameProblem ? 'alert' : undefined}>
                  {nameProblem || 'Use up to 80 characters.'}
                </p>
              </>
            ) : <p>Generate a take to hear it here.</p>}
            </section>
            </div>
            <div ref={operationStatus} tabIndex={-1} role="status">
              {operation && queuedTake === operation && status !== 'Stopping…' ? 'Waiting for the current voice request…' : status}
            </div>
            {(error || downloadError) && <p className="error" role="alert">{error || downloadError}</p>}
          </>
        )}
      </div>
      <footer className="voice-creator-actions">
        {models?.supported && models.canDownload && <span className="voice-creator-save-note">{selected && !canUse && !operation
          ? !auditioned.includes(selected) ? 'Hear this take in dialogue to continue.'
            : keepRecovery ? 'Confirm replacement above or cancel to keep your recovered voice.' : 'Check the voice name to continue.'
          : 'Applies when you choose ' + saveAction + '.'}</span>}
        {playing && !operation && <button ref={playbackStop} type="button" className="settings-btn" onClick={stopPlayback}>Stop</button>}
        <button type="button" className="settings-btn" onClick={() => finish()}>Cancel</button>
        {models?.canDownload !== false && <button type="button" className={canUse ? 'settings-btn primary' : 'settings-btn'} disabled={!canUse} onClick={() => {
          accepted.current = true;
          finish({ target, draft: id, take: selected, description: takes.find((take) => take.id === selected)?.description, name: name.trim() });
        }}>Use this voice</button>}
      </footer>
    </dialog>
  );
}

export function VoiceDesignerDownloads({ downloads }: { downloads: ReturnType<typeof useVoiceCreationStatus> }) {
  const { models, download, cancelDownload, error } = downloads;
  if (!models?.supported) return error ? <p role="alert">{error}</p> : null;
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
