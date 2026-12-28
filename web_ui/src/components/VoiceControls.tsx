// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { useEffect, useRef, useState, type ReactNode } from 'react';
import { api, ApiError } from '../api/client';
import { playCast, speakMessage } from './zonosSpeech';

/** 🔊 Synthesize a message and play it on this device. [messageIndex] lets
 *  the host speak it in the voice of whoever said that line (in a group,
 *  the member the message is stamped with, never a same-named one). */
export function SpeakButton({
  text,
  messageIndex,
  speechRef,
  scenario,
  icon,
}: {
  text: string;
  messageIndex?: number;
  speechRef?: string;
  scenario?: boolean;
  /** Additive (wide chat, PR 1a): a line icon instead of the 🔊 emoji. */
  icon?: ReactNode;
}) {
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const active = useRef<ReturnType<typeof speakMessage> | null>(null);
  useEffect(() => {
    setBusy(false);
    setError('');
    setNotice('');
    return () => {
      active.current?.stop();
      active.current = null;
    };
  }, [speechRef, text]);

  const speak = async () => {
    if (active.current) {
      active.current.stop();
      return;
    }
    if (!text.trim()) return;
    setError('');
    setNotice('');
    setBusy(true);
    try {
      const turn = active.current = scenario && speechRef
        ? playCast({ action: 'play', speechRef, text, messageIndex }, setNotice)
        : speakMessage(text, messageIndex, speechRef, setNotice);
      try {
        await turn.finished;
      } catch (reason) {
        if (active.current === turn) setError(reason instanceof Error ? reason.message : 'Could not play speech.');
      } finally {
        if (active.current === turn) {
          active.current = null;
          setBusy(false);
        }
      }
    } catch {
      setBusy(false);
      setError('The browser could not open audio playback.');
    }
  };

  const label = busy ? 'Stop speaking' : 'Speak this message';
  return (
    <>
      <button className="icon-btn" title={error || label} aria-label={label} onClick={speak}>
        {busy ? '■' : (icon ?? '🔊')}
      </button>
      {notice && <span className="muted small" role="status">{notice}</span>}
      {error && <span className="sr-only" role="alert">{error}</span>}
    </>
  );
}


const WORKLET_SRC = `
class FpPcmTap extends AudioWorkletProcessor {
  process(inputs) {
    const ch = inputs[0] && inputs[0][0];
    if (ch) this.port.postMessage(ch.slice(0));
    return true;
  }
}
registerProcessor('fp-pcm-tap', FpPcmTap);
`;

interface PcmRecorder {
  stop(): Promise<{ samples: Float32Array; sampleRate: number }>;
}

async function startPcmRecorder(): Promise<PcmRecorder> {
  const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
  const ctx = new AudioContext();
  await ctx.resume(); // iOS Safari: must resume inside the user gesture
  const source = ctx.createMediaStreamSource(stream);
  const chunks: Float32Array[] = [];
  const mute = ctx.createGain();
  mute.gain.value = 0;
  let cleanup: () => void;
  if (ctx.audioWorklet) {
    const url = URL.createObjectURL(new Blob([WORKLET_SRC], { type: 'application/javascript' }));
    try {
      await ctx.audioWorklet.addModule(url);
    } finally {
      URL.revokeObjectURL(url);
    }
    const node = new AudioWorkletNode(ctx, 'fp-pcm-tap');
    node.port.onmessage = (e) => chunks.push(e.data as Float32Array);
    source.connect(node);
    node.connect(mute).connect(ctx.destination);
    cleanup = () => {
      node.port.onmessage = null;
      node.disconnect();
    };
  } else {
    const node = ctx.createScriptProcessor(4096, 1, 1);
    node.onaudioprocess = (e) => chunks.push(new Float32Array(e.inputBuffer.getChannelData(0)));
    source.connect(node);
    node.connect(mute).connect(ctx.destination);
    cleanup = () => {
      node.onaudioprocess = null;
      node.disconnect();
    };
  }
  return {
    stop: async () => {
      cleanup();
      mute.disconnect();
      source.disconnect();
      stream.getTracks().forEach((t) => t.stop());
      const sampleRate = ctx.sampleRate;
      await ctx.close();
      let total = 0;
      for (const c of chunks) total += c.length;
      const samples = new Float32Array(total);
      let off = 0;
      for (const c of chunks) {
        samples.set(c, off);
        off += c.length;
      }
      return { samples, sampleRate };
    },
  };
}

/** Linear-interpolation downsample to Whisper's 16 kHz (fine for speech). */
function downsampleTo16k(samples: Float32Array, fromRate: number): Float32Array {
  const toRate = 16000;
  if (fromRate <= toRate) return samples;
  const outLen = Math.floor((samples.length * toRate) / fromRate);
  const out = new Float32Array(outLen);
  for (let i = 0; i < outLen; i++) {
    const pos = (i * fromRate) / toRate;
    const i0 = Math.floor(pos);
    const i1 = Math.min(i0 + 1, samples.length - 1);
    out[i] = samples[i0] + (samples[i1] - samples[i0]) * (pos - i0);
  }
  return out;
}

function encodeWavPcm16(samples: Float32Array, rate: number): Blob {
  const buf = new ArrayBuffer(44 + samples.length * 2);
  const v = new DataView(buf);
  const tag = (o: number, s: string) => {
    for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i));
  };
  tag(0, 'RIFF');
  v.setUint32(4, 36 + samples.length * 2, true);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  v.setUint32(16, 16, true); // classic 16-byte PCM fmt chunk
  v.setUint16(20, 1, true); // PCM
  v.setUint16(22, 1, true); // mono
  v.setUint32(24, rate, true);
  v.setUint32(28, rate * 2, true);
  v.setUint16(32, 2, true);
  v.setUint16(34, 16, true);
  tag(36, 'data');
  v.setUint32(40, samples.length * 2, true);
  let o = 44;
  for (let i = 0; i < samples.length; i++, o += 2) {
    const s = Math.max(-1, Math.min(1, samples[i]));
    v.setInt16(o, s < 0 ? s * 0x8000 : s * 0x7fff, true);
  }
  return new Blob([buf], { type: 'audio/wav' });
}

/** 🎤 Record on this device, upload, and hand the transcript back. Hidden by the
 *  caller unless STT is available and the page is a secure context. */
export function MicButton({
  onText,
  disabled,
  icon,
}: {
  onText: (text: string) => void;
  disabled?: boolean;
  /** Additive (wide chat, PR 1a): a line icon instead of the 🎤 emoji. */
  icon?: ReactNode;
}) {
  const [recording, setRecording] = useState(false);
  const [working, setWorking] = useState(false);
  const recorderRef = useRef<PcmRecorder | null>(null);

  const start = async () => {
    if (working || recorderRef.current) return;
    try {
      recorderRef.current = await startPcmRecorder();
      setRecording(true);
    } catch {
    }
  };

  const stop = async () => {
    const recorder = recorderRef.current;
    recorderRef.current = null;
    setRecording(false);
    if (!recorder) return;
    setWorking(true);
    try {
      const { samples, sampleRate } = await recorder.stop();
      const wav = encodeWavPcm16(downsampleTo16k(samples, sampleRate), Math.min(sampleRate, 16000));
      const r = await api.postBlob<{ text: string }>('/api/stt/transcribe', wav, 'wav');
      if (r.text) onText(r.text);
    } catch (e) {
      if (e instanceof ApiError && e.status !== 422) {
      }
    } finally {
      setWorking(false);
    }
  };

  return (
    <button
      className={`icon-btn mic${recording ? ' recording' : ''}`}
      title={recording ? 'Stop & transcribe' : 'Speak to type'}
      aria-label={recording ? 'Stop recording and transcribe' : 'Record voice to text'}
      aria-pressed={recording}
      disabled={disabled || working}
      onClick={recording ? stop : start}
    >
      {working ? '…' : recording ? '⏺' : (icon ?? '🎤')}
    </button>
  );
}
