// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../../api/client';
import { SessionHistoryDialog, type SessionSummary } from '../SessionHistoryDialog';

export function ChatHistoryModal({
  characterId, groupId, onClose, onNewChat,
}: {
  characterId?: string;
  groupId?: string;
  onClose: () => void;
  onNewChat: () => void;
}) {
  const navigate = useNavigate();
  const [sessions, setSessions] = useState<SessionSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const load = useCallback(async () => {
    const q = groupId
      ? `groupId=${encodeURIComponent(groupId)}`
      : `characterId=${encodeURIComponent(characterId ?? '')}`;
    try {
      const r = await api.get<{ sessions: SessionSummary[] }>(`/api/chat/sessions?${q}`);
      setSessions(r.sessions ?? []);
      setLoadError('');
    } catch (e) {
      setLoadError(e instanceof Error ? e.message : 'Could not load chat history.');
      throw e;
    }
  }, [characterId, groupId]);

  useEffect(() => {
    setLoading(true);
    void load().catch(() => undefined).finally(() => setLoading(false));
    // This modal is remounted for each library card.
  }, [load]);

  const openSession = async (sessionId: string) => {
    onClose();
    navigate('/chat?opening=1');
    try {
      if (groupId) await api.post('/api/chat/select-group', { groupId });
      else if (characterId) await api.post('/api/chat/select', { characterId });
      await api.post('/api/chat/session', { sessionId });
      navigate('/chat', { replace: true });
    } catch {
      navigate('/', { replace: true });
    }
  };

  return <SessionHistoryDialog
    title="Manage Chats"
    newLabel="+ Start new chat"
    sessions={sessions}
    loading={loading}
    loadError={loadError}
    onOpen={(id) => void openSession(id)}
    onNew={onNewChat}
    onDelete={async (ids) => {
      await api.post('/api/chat/session', {
        action: 'delete-many', sessionIds: ids, startReplacement: false,
      });
      await load();
    }}
    onRename={async (id, name, description) => {
      await api.post('/api/chat/session', { action: 'rename', sessionId: id, name, description });
      await load();
    }}
    onClose={onClose}
  />;
}
