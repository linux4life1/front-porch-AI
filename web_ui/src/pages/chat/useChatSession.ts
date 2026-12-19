// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Load / socket / history for the chat page. The page owns layout; this hook
// owns the GET /api/chat/state refresh, the multiplexed WS, and session switch.

import { useCallback, useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { api } from '../../api/client';
import { ChatSocket } from '../../api/ws';
import { NO_PROCESSING, type Processing } from '../../components/ProcessingOverlay';
import { resolveThemeColors } from '../../components/ChatThemeSettings';
import { parseSceneWire, sceneCssVars } from '../../theme/sceneTokens';
import { usePaintedThemeMode } from '../../theme/usePaintedThemeMode';
import { type GenStatus } from '../../components/ChatMessageList';
import { type SessionSummary } from '../../components/ConversationsDrawer';
import { useAuth } from '../../auth/AuthContext';
import { describeChatLoadFailure } from '../chatLoad';
import { type ChatState } from './chatState';
import { LiveTokenGate } from './liveTokenGate';
import { announceSettingsChanged } from '../../components/genPresets/genPresets';
/** The Chance Time modal's state: the parked event, whether Spin was
 * pressed, and the event's kind for the wheel's reveal. */
/** Socket events that refetch the chat state. `library_changed` is a card
 *  saved elsewhere — its own chat colours, set in the desktop's UI Settings,
 *  repaint this chat's bubbles (PR 8b `look`). */
export const CHAT_REFRESH_EVENTS: ReadonlySet<string> = new Set([
  'chat_updated',
  'generating',
  'settings_changed',
  'library_changed',
]);

type ChanceState ={ event: string; revealed: boolean; kind?: string; label?: string; emoji?: string };
type VoiceSnapshot = { ttsEnabled: boolean; sttAvailable: boolean; autoSendTranscription?: boolean };

function chanceKind(from: { kind?: string; label?: string; emoji?: string }) {
  return { kind: from.kind, label: from.label, emoji: from.emoji };
}

export function useChatSession() {
  const [searchParams] = useSearchParams();
  const opening = searchParams.get('opening') === '1';
  const { setAuthenticated } = useAuth();
  const [state, setState] = useState<ChatState | null>(null);
  const sessionIdRef = useRef<string | null>(null);
  const tokenSessionRef = useRef<string | null>(null);
  const tokenGateRef = useRef(new LiveTokenGate());
  const [loadError, setLoadError] = useState('');
  const [streaming, setStreaming] = useState('');
  const [streamingScenarioProse, setStreamingScenarioProse] = useState(false);
  const [chance, setChance] = useState<ChanceState | null>(null);
  const [imageProg, setImageProg] = useState<{ progress: number | null; preview: string | null } | null>(null);
  const [genStatus, setGenStatus] = useState<GenStatus | null>(null);
  const genLive = useRef(false);
  const [processing, setProcessing] = useState<Processing>(NO_PROCESSING);
  const processingSeq = useRef(0);
  const [showSessions, setShowSessions] = useState(false);
  const [sessions, setSessions] = useState<SessionSummary[]>([]);
  const [loadingSessions, setLoadingSessions] = useState(false);
  const [toolsBump, setToolsBump] = useState(0);
  const [voice, setVoice] = useState<VoiceSnapshot | null>(null);
  const [impersonateFill, setImpersonateFill] = useState<string | null>(null);
  const scrollRef = useRef<HTMLDivElement>(null);
  const loadingOlder = useRef(false);
  const refreshTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  const refreshIssued = useRef(0);
  const refreshApplied = useRef(0);

  const refresh = useCallback(async () => {
    const seqAtRequest = processingSeq.current;
    const mine = ++refreshIssued.current;
    let s: ChatState;
    try {
      s = await api.get<ChatState>('/api/chat/state');
    } catch (e) {
      if (mine < refreshApplied.current) return;
      const failure = describeChatLoadFailure(e);
      if (failure.signedOut) setAuthenticated(false);
      else console.warn('[chat] state refresh failed', e);
      setLoadError(failure.message);
      return;
    }
    if (mine < refreshApplied.current) return;
    refreshApplied.current = mine;
    setLoadError('');
    if (!s.isGenerating) tokenGateRef.current.replyOver();
    setState(s);
    sessionIdRef.current = s.sessionId;
    setChance((c) =>
      s.chanceTime?.pending ? c ?? { ...chanceKind(s.chanceTime), event: s.chanceTime.event ?? '', revealed: false } : null,
    );
    setToolsBump((b) => b + 1);
    if (
      seqAtRequest === processingSeq.current &&
      !s.isEvaluatingRealism &&
      !s.isCheckingCompletion &&
      !s.isGenerating
    ) {
      setProcessing(NO_PROCESSING);
    }
  }, [setAuthenticated]);

  const scheduleRefresh = useCallback(() => {
    if (refreshTimer.current !== null) clearTimeout(refreshTimer.current);
    refreshTimer.current = setTimeout(() => {
      refreshTimer.current = null;
      void refresh();
    }, 80);
  }, [refresh]);

  const loadVoice = useCallback(() => {
    api.get<VoiceSnapshot>('/api/voice/status')
      .then(setVoice)
      .catch((e: unknown) => console.warn('Could not read the voice settings', e));
  }, []);

  const clearLiveTurnUi = useCallback((replyInFlight: boolean) => {
    tokenGateRef.current.leaveChat(replyInFlight);
    setStreaming('');
    genLive.current = false;
    setGenStatus(null);
    setImageProg(null);
    setChance(null);
    tokenSessionRef.current = null;
  }, []);

  const wasOpening = useRef(false);
  useEffect(() => {
    if (opening) {
      wasOpening.current = true;
      return;
    }
    if (wasOpening.current) {
      wasOpening.current = false;
      void refresh();
    }
  }, [opening, refresh]);

  useEffect(() => {
    if (!state?.isBackfillingHistory) return;
    const t = setTimeout(() => {
      void refresh();
    }, 120);
    return () => clearTimeout(t);
  }, [state?.isBackfillingHistory, state?.messages.length, refresh]);

  useEffect(() => {
    void refresh();
    const socket = new ChatSocket((e) => {
      if (e.event === 'impersonate' && typeof e.data === 'string') {
        setImpersonateFill(e.data);
      } else if (e.event === 'impersonate_done') {
        setImpersonateFill(null);
        void refresh();
      } else if (e.event === 'token' && e.data) {
        if (!tokenGateRef.current.accepts()) return;
        if (!tokenSessionRef.current) {
          tokenSessionRef.current = sessionIdRef.current;
        }
        if (
          tokenSessionRef.current &&
          sessionIdRef.current &&
          tokenSessionRef.current !== sessionIdRef.current
        ) {
          return;
        }
        setStreamingScenarioProse(e.scenarioProse === true);
        setStreaming((prev) => prev + e.data);
      } else if (e.event === 'done' || e.event === 'error') {
        tokenGateRef.current.replyOver();
        genLive.current = false;
        setGenStatus(null);
        void refresh().finally(() => {
          setStreaming('');
          tokenSessionRef.current = null;
        });
      } else if (e.event === 'gen_status') {
        const wasLive = genLive.current;
        genLive.current = !!e.active;
        if (e.active && !wasLive) void refresh();
        setGenStatus((prev) => {
          if (!e.active) return null;
          const next = {
            phase: e.phase ?? '',
            elapsed: e.elapsed,
            busyWith: e.busyWith ?? null,
            queued: e.queued ?? 0,
            promptCur: e.promptCur ?? null,
            promptConfirmed: e.promptConfirmed ?? null,
            promptTotal: e.promptTotal ?? null,
            promptDone: !!e.promptDone,
            estFraction: e.estFraction ?? null,
            secondsLeft: e.secondsLeft ?? null,
            genCur: e.genCur ?? null,
            genTotal: e.genTotal ?? null,
          };
          return prev &&
            prev.phase === next.phase &&
            prev.elapsed === next.elapsed &&
            prev.busyWith === next.busyWith &&
            prev.queued === next.queued &&
            prev.promptCur === next.promptCur &&
            prev.promptConfirmed === next.promptConfirmed &&
            prev.promptTotal === next.promptTotal &&
            prev.promptDone === next.promptDone &&
            prev.estFraction === next.estFraction &&
            prev.secondsLeft === next.secondsLeft &&
            prev.genCur === next.genCur &&
            prev.genTotal === next.genTotal
            ? prev
            : next;
        });
      } else if (e.event === 'processing') {
        processingSeq.current += 1;
        setProcessing((prev) => {
          if (!e.active) return NO_PROCESSING;
          const next = {
            active: true,
            realism: !!e.realism,
            objective: !!e.objective,
            greeting: !!e.greeting,
            verifying: !!e.verifying,
            text: (e.text ?? '') as string,
          };
          return prev.active === next.active &&
            prev.realism === next.realism &&
            prev.objective === next.objective &&
            prev.greeting === next.greeting &&
            prev.verifying === next.verifying &&
            prev.text === next.text
            ? prev
            : next;
        });
      } else if (e.event === 'chance_time') {
        setChance(e.pending ? { ...chanceKind(e), event: e.data ?? '', revealed: false } : null);
      } else if (e.event === 'image_progress') {
        setImageProg(
          e.generating
            ? (prev) => ({
                progress: typeof e.progress === 'number' ? e.progress : null,
                preview: (e.preview as string | undefined) ?? prev?.preview ?? null,
              })
            : null,
        );
      } else if (
        e.event === 'chat_updated' && e.selectedSessionId !== undefined &&
        (e.selectedSessionId === null || e.selectedSessionId !== sessionIdRef.current)
      ) {
        // A selection from another client changes the target of every action.
        // Retire the old controls and fence off reads issued before the switch.
        if (refreshTimer.current !== null) clearTimeout(refreshTimer.current);
        refreshTimer.current = null;
        refreshApplied.current = refreshIssued.current + 1;
        sessionIdRef.current = null;
        clearLiveTurnUi(genLive.current || tokenSessionRef.current !== null);
        setShowSessions(false);
        setLoadError('');
        setState(null);
        void refresh();
      } else if (CHAT_REFRESH_EVENTS.has(e.event)) {
        scheduleRefresh();
        if (e.event === 'settings_changed') {
          announceSettingsChanged();
          loadVoice();
        }
      } else if (e.event === 'connected') {
        tokenGateRef.current.replyOver();
        setStreaming('');
        genLive.current = false;
        setGenStatus(null);
        void refresh();
      }
    });
    socket.connect();
    return () => {
      socket.close();
      if (refreshTimer.current !== null) clearTimeout(refreshTimer.current);
    };
  }, [refresh, scheduleRefresh, loadVoice, clearLiveTurnUi]);

  useEffect(() => {
    loadVoice();
  }, [loadVoice]);

  const themeMode = usePaintedThemeMode();
  useEffect(() => {
    const vars = {
      ...resolveThemeColors(state?.themeOverrides ?? null),
      ...sceneCssVars(parseSceneWire(state?.scene), themeMode),
    };
    const el = document.querySelector('.chat-view') as HTMLElement | null;
    if (!el) return;
    Object.entries(vars).forEach(([k, v]) => el.style.setProperty(k, v));
    el.classList.toggle('has-theme-bg', '--chat-bg-image' in vars);
    el.classList.toggle('has-scene', '--scene-layers' in vars);
    el.classList.toggle('has-scene-backdrop', !!state?.sceneBackdrop);
    return () => {
      Object.keys(vars).forEach((k) => el.style.removeProperty(k));
      el.classList.remove('has-theme-bg');
      el.classList.remove('has-scene');
      el.classList.remove('has-scene-backdrop');
    };
  }, [state?.themeOverrides, state?.scene, state?.sceneBackdrop, themeMode]);

  const stop = () => api.post('/api/chat/stop');
  const revealFate = () => setChance((c) => (c ? { ...c, revealed: true } : c));
  const acceptFate = async () => {
    const pending = chance;
    setChance(null);
    try {
      await api.post('/api/chat/chance-time/accept');
    } catch {
      if (pending) setChance(pending);
    }
  };
  const cancelRealism = () => {
    setProcessing(NO_PROCESSING);
    void api.post('/api/chat/cancel-realism').catch(() => {});
  };
  const dismissStoppedReply = async () => {
    try {
      await api.post('/api/chat/stopped-reply/dismiss');
    } catch (e) {
      console.warn('[chat] dismiss stopped-reply notice failed', e);
    }
    await refresh();
  };

  const skipObjectiveCheck = () => {
    setProcessing(NO_PROCESSING);
    api.post('/api/chat/skip-objective-check').catch((e: unknown) => {
      console.warn('Skip goal check failed', e);
    });
  };

  const openSessions = async () => {
    setShowSessions(true);
    setLoadingSessions(true);
    try {
      const r = await api.get<{ sessions: SessionSummary[] }>('/api/chat/sessions');
      setSessions(r.sessions ?? []);
    } catch {
      setSessions([]);
    } finally {
      setLoadingSessions(false);
    }
  };
  const onTranscriptScroll = useCallback(() => {
    const el = scrollRef.current;
    if (!el || loadingOlder.current) return;
    if (!state?.hasOlderHistory || state.isBackfillingHistory) return;
    if (el.scrollTop > 64) return;
    loadingOlder.current = true;
    void api
      .post('/api/chat/history-older')
      .then(() => refresh())
      .finally(() => {
        loadingOlder.current = false;
      });
  }, [state?.hasOlderHistory, state?.isBackfillingHistory, refresh]);

  const [switching, setSwitching] = useState(false);
  const switchChat = async (body: Record<string, unknown>) => {
    setShowSessions(false);
    clearLiveTurnUi(!!state?.isGenerating || streaming !== '');
    setSwitching(true);
    try {
      await api.post('/api/chat/session', body);
      await refresh();
    } finally {
      setSwitching(false);
    }
  };
  const loadSession = (sessionId: string) => switchChat({ sessionId });
  const newChat = () => switchChat({ action: 'new' });

  return {
    opening,
    switching,
    state,
    loadError,
    streaming,
    streamingScenarioProse,
    replying: !!state?.isGenerating || streaming !== '',
    chance,
    imageProg,
    genStatus,
    processing,
    showSessions,
    setShowSessions,
    sessions,
    loadingSessions,
    toolsBump,
    voice,
    impersonateFill,
    scrollRef,
    onTranscriptScroll,
    refresh,
    stop,
    revealFate,
    acceptFate,
    cancelRealism,
    dismissStoppedReply,
    skipObjectiveCheck,
    openSessions,
    loadSession,
    newChat,
  };
}
