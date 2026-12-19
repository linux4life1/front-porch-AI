// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// WebSocket client for the rewritten server's single multiplexed channel
// (/api/ws). The HttpOnly session cookie authenticates the upgrade — no token
// in the URL. Reconnects with backoff so a phone waking from sleep re-syncs.

export type WsEvent = {
  event: string;
  data?: string;
  scenarioProse?: boolean;
  id?: string | number;
  name?: string;
  theme?: unknown;
  bubbleOpacity?: unknown;
  appearance?: unknown;
  error?: string;
  message?: string;
  characterId?: string;
  selectedSessionId?: string | null;
  proposal?: unknown;
  index?: number;
  firstMessage?: string;
  alternateGreetings?: string[];
  personality?: string;
  scenario?: string;
  facts?: unknown;
  field?: string;
  lorebook?: unknown;
  description?: string;
  climateEnabled?: boolean;
  biome?: unknown;
  recursiveScanning?: boolean;
  scanDepth?: number;
  tokenBudget?: number;
  entries?: unknown;
  root?: unknown;
  places?: unknown;
  active?: boolean;
  realism?: boolean;
  objective?: boolean;
  greeting?: boolean;
  verifying?: boolean;
  text?: string;
  progress?: number;
  status?: string;
  generating?: boolean;
  pending?: boolean;
  kind?: string;
  label?: string;
  emoji?: string;
  preview?: string;
  phase?: string;
  elapsed?: number;
  busyWith?: string | null;
  queued?: number;
  promptCur?: number | null;
  promptConfirmed?: number | null;
  promptTotal?: number | null;
  promptDone?: boolean;
  estFraction?: number | null;
  secondsLeft?: number | null;
  genCur?: number | null;
  genTotal?: number | null;
  speedTest?: unknown;
};

export class ChatSocket {
  private ws: WebSocket | null = null;
  private closed = false;
  private backoff = 500;
  private readonly onEvent: (e: WsEvent) => void;

  constructor(onEvent: (e: WsEvent) => void) {
    this.onEvent = onEvent;
  }

  connect(): void {
    this.closed = false;
    const proto = location.protocol === 'https:' ? 'wss' : 'ws';
    const url = `${proto}://${location.host}/api/ws`;
    const ws = new WebSocket(url);
    this.ws = ws;

    ws.onopen = () => {
      this.backoff = 500;
    };
    ws.onmessage = (msg) => {
      try {
        this.onEvent(JSON.parse(msg.data as string) as WsEvent);
      } catch {
        /* ignore malformed frame */
      }
    };
    ws.onclose = () => {
      if (this.ws !== ws) return;
      this.ws = null;
      if (!this.closed) this.scheduleReconnect();
    };
    ws.onerror = () => ws.close();
  }

  private scheduleReconnect(): void {
    const delay = Math.min(this.backoff, 10000);
    this.backoff = delay * 2;
    setTimeout(() => {
      if (!this.closed) this.connect();
    }, delay);
  }

  ping(): void {
    this.ws?.send(JSON.stringify({ type: 'ping' }));
  }

  close(): void {
    this.closed = true;
    const ws = this.ws;
    this.ws = null;
    if (!ws) return;
    if (ws.readyState === WebSocket.CONNECTING) {
      ws.onmessage = null;
      ws.onerror = null;
      ws.onopen = () => ws.close();
      return;
    }
    ws.close();
  }
}
