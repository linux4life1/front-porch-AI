// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useRef, useState } from 'react';

import { api } from '../api/client';

export function ZonosVoiceImport<Status>({ onImport }: {
  onImport: (id: string, status: Status) => void;
}) {
  const fileInput = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const select = async (file: File) => {
    if (busy) return;
    setError('');
    if (file.size > 6 * 1024 * 1024) {
      setError('Choose a WAV reference under 6 MB.');
      return;
    }
    setBusy(true);
    try {
      const result = await api.upload<{ id: string; status: Status }>('/api/voice/zonos/import', file);
      onImport(result.id, result.status);
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Could not read or save the WAV reference.');
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <input ref={fileInput} type="file" accept=".wav,audio/wav" hidden onChange={(event) => {
        const file = event.currentTarget.files?.[0];
        event.currentTarget.value = '';
        if (file) void select(file);
      }} />
      <button type="button" className="settings-btn" disabled={busy} onClick={() => fileInput.current?.click()}>
        {busy ? 'Importing voice…' : 'Import WAV reference'}
      </button>
      {error && <p className="error" role="alert">{error}</p>}
    </>
  );
}
