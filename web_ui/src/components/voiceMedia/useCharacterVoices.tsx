// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import { useEffect, useState } from 'react';
import { api } from '../../api/client';

export interface VoiceStatus {
  creatorChatStatus?: string;
  zonosModel?: { phase: string };
  canImportVoice?: boolean; zonosSupported?: boolean;
  zonosPackPresent?: boolean; zonosSteeringReady?: boolean;
  ttsEnabled?: boolean;
  ttsEngine?: string;
  globalVoice?: string;
  characterVoices?: { id: string; name: string; gender?: string }[];
}

// A failed or unfinished request says nothing about a saved assignment.
// Keep the editor's voice ID untouched until a successful response arrives.
export function useCharacterVoices(target: string) {
  const [voiceStatus, setVoiceStatus] = useState<VoiceStatus | null>(null);
  const [attempt, setAttempt] = useState(0);
  const [failed, setFailed] = useState(false);
  const retryVoices = () => {
    setFailed(false);
    setAttempt((n) => n + 1);
  };
  useEffect(() => {
    let active = true;
    void api.get<VoiceStatus>('/api/voice/status').then((status) => {
      if (active) {
        setVoiceStatus(status);
        setFailed(false);
      }
    }).catch(() => { if (active) setFailed(true); });
    return () => { active = false; };
  }, [target, attempt]);

  useEffect(() => {
    const phase = voiceStatus?.zonosModel?.phase;
    if (failed || !phase || !['checking', 'verifying', 'downloading'].includes(phase)) return;
    const timer = window.setTimeout(() => setAttempt((n) => n + 1), 1500);
    return () => window.clearTimeout(timer);
  }, [voiceStatus, failed]);

  const voiceNotice = failed
    ? <p role="alert">Could not load saved voices. <button type="button" onClick={retryVoices}>Retry</button></p>
    : !voiceStatus && <p role="status">Loading saved voices…</p>;
  return { voiceStatus, setVoiceStatus, retryVoices, voiceNotice };
}
