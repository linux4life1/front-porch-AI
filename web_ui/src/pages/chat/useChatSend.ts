// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Send / continue / regen (and the sibling transcript mutations). `postChatSend`
// stays in chatSend.ts — this hook is the page wiring around it.

import { useCallback, useRef, useState } from 'react';
import { api } from '../../api/client';
import { type ChatThemeOverrides, type Message } from '../../components/chatTypes';
import { joinMessageEdit } from '../../components/messageEdit';
import { postChatSend } from '../chatSend';
import { describeActionFailure } from './chatActionError';

/** A transcript change waiting on the user's yes (see ChatOverlays). */
export interface PendingConfirm {
  kind: 'delete' | 'fork';
  index: number;
}

export function useChatSend(refresh: () => Promise<void>) {
  const [sendError, setSendError] = useState<
    { text: string; message: string; retrying: boolean } | null
  >(null);
  const [editTarget, setEditTarget] = useState<{ index: number; text: string } | null>(null);
  const [reprocessIndex, setReprocessIndex] = useState<number | null>(null);

  const sendMessage = useCallback(async (text: string, imageBase64?: string) => {
    const t = text.trim();
    if (!t && !imageBase64) return;
    const outcome = await postChatSend(t, (p, b) => api.post(p, b), imageBase64);
    if (!outcome.ok) {
      setSendError({ text: outcome.text, message: outcome.message, retrying: false });
      return;
    }
    setSendError(null);
    await refresh().catch((e) => console.warn('[chat] refresh after send failed', e));
  }, [refresh]);

  const retrySend = async () => {
    const failed = sendError;
    if (!failed || failed.retrying) return;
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
    try {
      await api.post(
        '/api/chat/regenerate',
        Object.keys(body).length ? body : undefined,
      );
      await refresh();
    } catch (e) {
      failed('regenerate that reply', e);
    }
  }, [refresh, failed]);
  const continueGen = useCallback(async () => {
    try {
      await api.post('/api/chat/continue');
      await refresh();
    } catch (e) {
      failed('continue that reply', e);
    }
  }, [refresh, failed]);
  const [pendingConfirm, setPendingConfirm] = useState<PendingConfirm | null>(null);
  const fork = useCallback((index: number) => setPendingConfirm({ kind: 'fork', index }), []);
  const del = useCallback((index: number) => setPendingConfirm({ kind: 'delete', index }), []);
  const cancelPending = useCallback(() => setPendingConfirm(null), []);
  const confirmPending = useCallback(async () => {
    const asked = pendingConfirm;
    setPendingConfirm(null);
    if (!asked) return;
    const { kind, index } = asked;
    try {
      await api.post(kind === 'delete' ? '/api/chat/delete' : '/api/chat/fork', { index });
      await refresh();
    } catch (e) {
      failed(kind === 'delete' ? 'delete that message' : 'branch the chat from there', e);
    }
  }, [pendingConfirm, refresh, failed]);
  const swipe = useCallback(async (
    messageIndex: number,
    direction: number,
    critique?: string,
  ) => {
    const trimmed = (critique ?? '').trim();
    try {
      await api.post('/api/chat/swipe', {
        messageIndex,
        direction,
        ...(trimmed ? { critique: trimmed } : {}),
      });
      await refresh();
    } catch (e) {
      failed('swipe that reply', e);
    }
  }, [refresh, failed]);
  const beginEdit = useCallback((m: Message) => {
    setEditTarget({ index: m.index, text: joinMessageEdit(m.thinkingContent ?? '', m.text) });
  }, []);
  const saveEdit = async (text: string) => {
    if (!editTarget) return;
    try {
      await api.post('/api/chat/edit', { index: editTarget.index, text });
    } catch (e) {
      console.warn('[chat] edit failed', e);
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
    try {
      await api.post('/api/chat/author-note', {
        authorNote: note,
        strength,
        ...(enabled === undefined ? {} : { enabled }),
      });
      await refresh();
    } catch (e) {
      failed("save the author's note", e);
    } finally {
      noteSaveInFlight.current = false;
      setSavingAuthorNote(false);
    }
  };
  const saveTheme = async (overrides: ChatThemeOverrides) => {
    try {
      await api.post('/api/chat/theme-overrides', overrides);
      await refresh();
    } catch (e) {
      failed('save the chat theme', e);
    }
  };

  const submitReprocess = async (critique: string, onlyNeeds: string[]) => {
    if (reprocessIndex === null) return;
    await api.post('/api/chat/reprocess-needs', {
      index: reprocessIndex,
      critique,
      ...(onlyNeeds.length > 0 ? { needs: onlyNeeds } : {}),
    });
    await refresh();
    setReprocessIndex(null);
  };
  const submitReprocessFeelings = async () => {
    if (reprocessIndex === null) return;
    await api.post('/api/chat/reprocess-feelings', { index: reprocessIndex });
    await refresh();
    setReprocessIndex(null);
  };
  const revertNeeds = useCallback(async (index: number) => {
    try {
      await api.post('/api/chat/revert-needs-reprocess', { index });
      await refresh();
    } catch (e) {
      failed('undo that redo', e);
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
    reprocessIndex,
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
