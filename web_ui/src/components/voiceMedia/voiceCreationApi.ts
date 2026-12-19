// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState } from 'react';
import { api } from '../../api/client';

export const voiceCreationUrl = '/api/voice/creator';
export const voiceDesigners = { qwen: 'Qwen VoiceDesign', moss: 'MOSS' } as const;
export const sampleScript = "I'll leave the blue lantern by the window, and we can talk when the station is quiet.";
export type VoiceDesigner = keyof typeof voiceDesigners;

export type CreatorModel = {
  memoryGiB?: number;
  phase: 'checking' | 'missing' | 'downloading' | 'verifying' | 'ready' | 'repair' | 'failed';
  totalBytes: number;
  progress: number | null;
  error: string | null;
};

export type CreatorStatus = {
  supported: boolean | null;
  canDownload: boolean;
  setupProvider?: VoiceDesigner | null;
  setupErrorProvider?: VoiceDesigner | null;
  settingUp?: boolean; setupError?: string; libraryFull?: boolean; reservedSlots?: number;
  renderer: CreatorModel;
  providers: Partial<Record<VoiceDesigner, CreatorModel>>;
};

export type PendingVoice = { target: string; draft: string; take: string; name: string; description?: string; restored?: boolean };

export function voiceDraftId() {
  // A hosted deployment can be served over local HTTP. getRandomValues is
  // available there, whereas randomUUID requires a secure context.
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export function voiceNameProblem(value: string) {
  const name = value.trim();
  if (!name || Array.from(name).length > 80) return 'Use a voice name between 1 and 80 characters.';
  if (Array.from(name).some((ch) => ch.charCodeAt(0) < 32 || ch.charCodeAt(0) === 127)) {
    return 'Remove tabs and control characters from the voice name.';
  }
  return '';
}

export function discardVoiceDraft(draft: Pick<PendingVoice, 'target' | 'draft'>) {
  return api.post(`${voiceCreationUrl}/discard`, draft).catch(() => {});
}

export function usePendingVoice(recoverTarget?: string) {
  const [pending, setPending] = useState<PendingVoice | null>(null);
  const [error, setError] = useState('');
  const changing = useRef(false);
  const [busy, setBusy] = useState(false);
  const owned = useRef<PendingVoice | null>(null);
  const editedTarget = useRef<string | undefined>(undefined);
  useEffect(() => {
    if (!recoverTarget) return;
    let current = true;
    void api.post<{ pending: PendingVoice | null }>(`${voiceCreationUrl}/pending`, { target: recoverTarget }).then(({ pending: restored }) => {
      if (!current || editedTarget.current === recoverTarget || !restored) return;
      const recovered = { ...restored, restored: true };
      owned.current = recovered;
      setPending(recovered);
    }).catch(() => {});
    return () => { current = false; };
  }, [recoverTarget]);
  useEffect(() => () => {
    if (owned.current && !owned.current.restored) void discardVoiceDraft(owned.current);
  }, []);
  const select = async (value: PendingVoice | null, alreadyReleased = false) => {
    editedTarget.current = recoverTarget;
    if (changing.current) {
      if (value) void discardVoiceDraft(value);
      return false;
    }
    const previous = owned.current;
    setError('');
    if (!alreadyReleased && previous && previous.draft !== value?.draft) {
      changing.current = true;
      setBusy(true);
      try {
        await api.post(`${voiceCreationUrl}/discard`, { target: previous.target, draft: previous.draft, take: previous.take });
      } catch (e) {
        if (value) void discardVoiceDraft(value);
        setError(e instanceof Error ? e.message : 'Could not clear the previous voice. Try again.');
        return false;
      } finally {
        changing.current = false;
        setBusy(false);
      }
    }
    owned.current = value;
    setPending(value);
    return true;
  };
  return { pending, select, error, busy, isChanging: () => changing.current };
}

export function useVoiceCreationStatus() {
  const [revision, setRevision] = useState(0);
  const [connectionError, setConnectionError] = useState('');
  const [models, setModels] = useState<CreatorStatus | null>(null);
  const [error, setError] = useState('');
  useEffect(() => {
    let timer: number | undefined;
    let current = true;
    const refresh = async () => {
      try {
        const next = await api.get<CreatorStatus>(`${voiceCreationUrl}/status`);
        if (current) {
          setConnectionError('');
          setModels(next);
          // Settings and creator each read the same host job. Continue polling
          // a ready model occasionally so a download begun elsewhere appears.
          const busy = [next.renderer, ...Object.values(next.providers)].some((model) =>
            ['checking', 'downloading', 'verifying'].includes(model.phase),
          );
          timer = window.setTimeout(refresh, next.settingUp || busy || next.supported === null ? 900 : 2500);
        }
      } catch {
        if (current) {
          setConnectionError('Could not check voice creation on this host. Retrying…');
          timer = window.setTimeout(refresh, 2500);
        }
      }
    };
    void refresh();
    return () => {
      current = false;
      window.clearTimeout(timer);
    };
  }, [revision]);

  const updateDownload = async (provider: VoiceDesigner | 'zonos3', action: 'install' | 'cancel-install', setup = false) => {
    setError('');
    try {
      setModels(await api.post<CreatorStatus>(`${voiceCreationUrl}/${action}`, { provider, setup }));
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Could not update the download.');
    }
  };

  return {
    models,
    retry: () => setRevision((current) => current + 1),
    setup: (provider: VoiceDesigner, cancel = false) => updateDownload(provider, cancel ? 'cancel-install' : 'install', true),
    download: (provider: VoiceDesigner | 'zonos3') => updateDownload(provider, 'install'),
    cancelDownload: (provider: VoiceDesigner | 'zonos3') => updateDownload(provider, 'cancel-install'),
    error: connectionError || error,
  };
}
