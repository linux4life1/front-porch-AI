// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Send / continue / regen (and the sibling transcript mutations). `postChatSend`
// stays in chatSend.ts — this hook is the page wiring around it.

import { useCallback, useEffect, useRef, useState } from 'react';
import { ApiError, api } from '../../api/client';
import { type ChatThemeOverrides, type Message } from '../../components/chatTypes';
import { joinMessageEdit } from '../../components/messageEdit';
import { postChatSend } from '../chatSend';
import { describeActionFailure } from './chatActionError';

/** A transcript change waiting on the user's yes (see ChatOverlays). */
export interface PendingConfirm {
  kind: 'delete' | 'fork';
  index: number;
  sessionId?: string | null;
}

export interface EditTarget {
  index: number;
  text: string;
  sessionId?: string | null;
}

const STALE_CHAT_ERROR = 'Chat switched to another conversation. Reload and try again.';

function isStaleConflict(e: unknown): boolean {
  return e instanceof ApiError && e.status === 409 && e.payload.code === 'stale_session';
}

export function useChatSend(refresh: () => Promise<void>, sessionId: string | null = null) {
  const sessionIdRef = useRef<string | null>(sessionId);
  sessionIdRef.current = sessionId;

  const [sendError, setSendError] = useState<
    { text: string; message: string; retrying: boolean } | null
  >(null);
  const [editTarget, setEditTarget] = useState<EditTarget | null>(null);
  const [reprocessTarget, setReprocessTarget] = useState<
    { index: number; sessionId: string | null } | null
  >(null);
  const [pendingConfirm, setPendingConfirm] = useState<PendingConfirm | null>(null);

  // Clear pending transcript actions whenever the active conversation changes
  // (including while a remote switch hides the old chat to load the next one).
  useEffect(() => {
    setPendingConfirm(null);
    setEditTarget(null);
    setReprocessTarget(null);
    setSendError(null);
  }, [sessionId]);

  const setReprocessIndex = useCallback((index: number | null) => {
    setReprocessTarget(index === null ? null : { index, sessionId: sessionIdRef.current });
  }, []);

  const sendMessage = useCallback(async (text: string, imageBase64?: string) => {
    const t = text.trim();
    if (!t && !imageBase64) return;
    const origin = sessionIdRef.current;
    const outcome = await postChatSend(t, (p, b) => api.post(p, b), imageBase64, origin);
    if (origin !== sessionIdRef.current) return;
    if (!outcome.ok) {
      setSendError({ text: outcome.text, message: outcome.message, retrying: false });
      return;
    }
    setSendError(null);
    await refresh().catch((e) => console.warn('[chat] refresh after send failed', e));
  }, [refresh]);

  const retrySend = async () => {
    const failed = sendError;
    if (!failed || failed.retrying || sessionId !== sessionIdRef.current) return;
    setSendError({ ...failed, retrying: true });
    await sendMessage(failed.text);
  };

  const [actionError, setActionError] = useState<string | null>(null);
  const failed = useCallback((what: string, e: unknown) => {
    console.warn(`[chat] ${what} failed`, e);
    setActionError(describeActionFailure(what, e));
  }, []);

  const regenerate = useCallback(async (
    critique?: string,
    lookup?: { source: 'web' | 'wiki'; query: string },
    target?: 'mainCharacter',
  ) => {
    const trimmed = (critique ?? '').trim();
    const query = lookup?.query.trim() ?? '';
    const body: Record<string, string> = {};
    if (trimmed) body.critique = trimmed;
    if (query && lookup?.source === 'web') body.webQuery = query;
    if (query && lookup?.source === 'wiki') body.wikiQuery = query;
    if (target === 'mainCharacter') body.target = target;
    if (sessionIdRef.current) body.sessionId = sessionIdRef.current;
    try {
      await api.post(
        '/api/chat/regenerate',
        Object.keys(body).length ? body : undefined,
      );
      await refresh();
    } catch (e) {
      failed('regenerate that reply', e);
      if (isStaleConflict(e)) void refresh();
    }
  }, [refresh, failed]);
  const continueGen = useCallback(async () => {
    const sid = sessionIdRef.current;
    try {
      await api.post('/api/chat/continue', sid ? { sessionId: sid } : undefined);
      await refresh();
    } catch (e) {
      failed('continue that reply', e);
      if (isStaleConflict(e)) void refresh();
    }
  }, [refresh, failed]);
  const fork = useCallback(
    (index: number) => setPendingConfirm({ kind: 'fork', index, sessionId: sessionIdRef.current }),
    [],
  );
  const del = useCallback(
    (index: number) => setPendingConfirm({ kind: 'delete', index, sessionId: sessionIdRef.current }),
    [],
  );
  const cancelPending = useCallback(() => setPendingConfirm(null), []);
  const confirmPending = useCallback(async () => {
    const asked = pendingConfirm;
    setPendingConfirm(null);
    if (!asked) return;
    const { kind, index, sessionId: targetSession } = asked;
    const actionLabel = kind === 'delete' ? 'delete that message' : 'branch the chat from there';
    if (targetSession && sessionIdRef.current !== targetSession) {
      failed(actionLabel, new ApiError(409, STALE_CHAT_ERROR, { code: 'stale_session' }));
      void refresh();
      return;
    }
    try {
      await api.post(kind === 'delete' ? '/api/chat/delete' : '/api/chat/fork', {
        index,
        ...(targetSession ? { sessionId: targetSession } : {}),
      });
      await refresh();
    } catch (e) {
      failed(actionLabel, e);
      if (isStaleConflict(e)) void refresh();
    }
  }, [pendingConfirm, refresh, failed]);
  const swipe = useCallback(async (
    messageIndex: number,
    direction: number,
    critique?: string,
  ) => {
    const trimmed = (critique ?? '').trim();
    const sid = sessionIdRef.current;
    try {
      await api.post('/api/chat/swipe', {
        messageIndex,
        direction,
        ...(trimmed ? { critique: trimmed } : {}),
        ...(sid ? { sessionId: sid } : {}),
      });
      await refresh();
    } catch (e) {
      failed('swipe that reply', e);
      if (isStaleConflict(e)) void refresh();
    }
  }, [refresh, failed]);
  const beginEdit = useCallback((m: Message) => {
    setEditTarget({
      index: m.index,
      text: joinMessageEdit(m.thinkingContent ?? '', m.text),
      sessionId: sessionIdRef.current,
    });
  }, []);
  const saveEdit = async (text: string) => {
    const target = editTarget;
    if (!target) return;
    if (target.sessionId && sessionIdRef.current !== target.sessionId) {
      const err = new ApiError(409, STALE_CHAT_ERROR, { code: 'stale_session' });
      setEditTarget(null);
      failed('save your edit', err);
      void refresh();
      throw new Error(describeActionFailure('save your edit', err));
    }
    try {
      await api.post('/api/chat/edit', {
        index: target.index,
        text,
        ...(target.sessionId ? { sessionId: target.sessionId } : {}),
      });
    } catch (e) {
      console.warn('[chat] edit failed', e);
      if (isStaleConflict(e)) {
        setEditTarget(null);
        failed('save your edit', e);
        void refresh();
      }
      throw new Error(describeActionFailure('save your edit', e));
    }
    setEditTarget(null);
    await refresh();
  };
  // Both controls write the note. Keep the lock here because hiding the
  // desktop sidebar unmounts it while the request can still be in flight.
  const [savingAuthorNote, setSavingAuthorNote] = useState(false);
  // A second call can arrive before React disables the controls.
  const noteSaveInFlight = useRef(false);
  const saveAuthorNote = async (note: string, strength: number, enabled?: boolean) => {
    if (noteSaveInFlight.current) return;
    noteSaveInFlight.current = true;
    setSavingAuthorNote(true);
    const sid = sessionIdRef.current;
    try {
      await api.post('/api/chat/author-note', {
        authorNote: note,
        strength,
        ...(enabled === undefined ? {} : { enabled }),
        ...(sid ? { sessionId: sid } : {}),
      });
      await refresh();
    } catch (e) {
      failed("save the author's note", e);
      if (isStaleConflict(e)) void refresh();
    } finally {
      noteSaveInFlight.current = false;
      setSavingAuthorNote(false);
    }
  };
  const saveTheme = async (overrides: ChatThemeOverrides) => {
    const sid = sessionIdRef.current;
    try {
      await api.post('/api/chat/theme-overrides', {
        ...overrides,
        ...(sid ? { sessionId: sid } : {}),
      });
      await refresh();
    } catch (e) {
      failed('save the chat theme', e);
      if (isStaleConflict(e)) void refresh();
    }
  };

  const submitReprocess = async (critique: string, onlyNeeds: string[]) => {
    const target = reprocessTarget;
    if (target === null) return;
    if (target.sessionId && sessionIdRef.current !== target.sessionId) {
      const err = new ApiError(409, STALE_CHAT_ERROR, { code: 'stale_session' });
      setReprocessTarget(null);
      failed('reprocess that reply', err);
      void refresh();
      throw err;
    }
    try {
      await api.post('/api/chat/reprocess-needs', {
        index: target.index,
        critique,
        ...(onlyNeeds.length > 0 ? { needs: onlyNeeds } : {}),
        ...(target.sessionId ? { sessionId: target.sessionId } : {}),
      });
    } catch (e) {
      if (isStaleConflict(e)) {
        setReprocessTarget(null);
        failed('reprocess that reply', e);
        void refresh();
      }
      throw e;
    }
    await refresh();
    setReprocessTarget(null);
  };
  const submitReprocessFeelings = async () => {
    const target = reprocessTarget;
    if (target === null) return;
    if (target.sessionId && sessionIdRef.current !== target.sessionId) {
      const err = new ApiError(409, STALE_CHAT_ERROR, { code: 'stale_session' });
      setReprocessTarget(null);
      failed('reprocess feelings', err);
      void refresh();
      throw err;
    }
    try {
      await api.post('/api/chat/reprocess-feelings', {
        index: target.index,
        ...(target.sessionId ? { sessionId: target.sessionId } : {}),
      });
    } catch (e) {
      if (isStaleConflict(e)) {
        setReprocessTarget(null);
        failed('reprocess feelings', e);
        void refresh();
      }
      throw e;
    }
    await refresh();
    setReprocessTarget(null);
  };
  const revertNeeds = useCallback(async (index: number) => {
    const sid = sessionIdRef.current;
    try {
      await api.post('/api/chat/revert-needs-reprocess', {
        index,
        ...(sid ? { sessionId: sid } : {}),
      });
      await refresh();
    } catch (e) {
      failed('undo that redo', e);
      if (isStaleConflict(e)) void refresh();
    }
  }, [refresh, failed]);

  return {
    sendError,
    setSendError,
    actionError,
    setActionError,
    reportActionFailure: failed,
    editTarget,
    setEditTarget,
    reprocessIndex: reprocessTarget?.index ?? null,
    setReprocessIndex,
    sendMessage,
    retrySend,
    regenerate,
    continueGen,
    fork,
    swipe,
    del,
    pendingConfirm,
    confirmPending,
    cancelPending,
    beginEdit,
    saveEdit,
    savingAuthorNote,
    saveAuthorNote,
    saveTheme,
    submitReprocess,
    submitReprocessFeelings,
    revertNeeds,
  };
}
