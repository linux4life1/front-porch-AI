// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useRef, useState, type ReactNode } from 'react';
import { ConfirmDialog } from './library/LibraryDialogs';
import { IconEdit, IconTrash } from './chatLineIcons';

export interface SessionSummary {
  id: string;
  preview: string;
  message_count: number;
  user_message_count: number;
  date: string;
  session_name?: string;
  session_description?: string;
  parent_session?: string;
  fork_index?: number;
  last_model?: string;
  is_current?: boolean;
}

function formatDate(iso: string) {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${date.getHours()}:${pad(date.getMinutes())}`;
}

function label(session: SessionSummary) {
  return session.session_name || session.preview;
}

/** Shared responsive list for library history and the in-chat folder. */
export function SessionHistoryDialog({
  title, sessions, loading, loadError, activeSessionId,
  onOpen, onNew, onDelete, onRename, onClose, extra, transferBusy = false,
}: {
  title: string;
  sessions: SessionSummary[];
  loading: boolean;
  loadError?: string;
  activeSessionId?: string | null;
  onOpen: (id: string) => void;
  onNew: () => void;
  onDelete: (ids: string[]) => Promise<void>;
  onRename: (id: string, name: string, description: string) => Promise<void>;
  onClose: () => void;
  extra?: ReactNode;
  transferBusy?: boolean;
}) {
  const [selected, setSelected] = useState<Set<string>>(() => new Set());
  const [pending, setPending] = useState<SessionSummary[] | null>(null);
  const [editing, setEditing] = useState<SessionSummary | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const running = useRef(false);
  const chosen = sessions.filter((s) => selected.has(s.id));
  const all = sessions.length > 0 && chosen.length === sessions.length;
  const blocked = busy || loading || pending !== null || editing !== null || transferBusy;

  const mutate = async (operation: () => Promise<void>) => {
    if (running.current) return;
    running.current = true;
    setBusy(true);
    setError('');
    try {
      await operation();
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Could not update chats.');
    } finally {
      running.current = false;
      setBusy(false);
    }
  };
  const toggle = (id: string, checked: boolean) => {
    setSelected((previous) => {
      const next = new Set(previous);
      if (checked) next.add(id);
      else next.delete(id);
      return next;
    });
  };

  return (
    <div className="drawer-backdrop center" onClick={(e) => {
      if (e.target === e.currentTarget && !blocked) onClose();
    }}>
      <div className="modal chat-history-modal" role="dialog" aria-label={title}>
        <div className="drawer-head session-dialog-title">
          <svg width="20" height="20" viewBox="0 0 24 24" aria-hidden fill="none" stroke="currentColor" strokeWidth="2">
            <path d="M3 4h18v13H8l-5 4V4Z" strokeLinejoin="round" />
          </svg>
          <span>{title}</span>
        </div>
        <button className="ghost new-chat session-new" disabled={blocked} onClick={onNew}>+ Start New Chat</button>
        {extra && <fieldset className="session-extra" disabled={busy || loading || pending !== null || editing !== null}>{extra}</fieldset>}
        <div className="session-select-tools">
          <button className="link-btn session-text-action" disabled={blocked || sessions.length === 0} onClick={() => setSelected(
            all ? new Set() : new Set(sessions.map((s) => s.id)),
          )}>{all ? 'Clear selection' : 'Select all'}</button>
          <span>{chosen.length} selected</span>
          <button className="danger-btn session-text-action" disabled={blocked || chosen.length === 0}
            onClick={() => setPending(chosen)}><IconTrash /> Delete selected</button>
        </div>
        {(error || loadError) && <p className="error" role="alert">{error || loadError}</p>}
        {busy && <p className="muted" role="status">Updating chats…</p>}
        {loading ? (
          <div className="centered"><div className="spinner" /></div>
        ) : sessions.length === 0 ? (
          <p className="muted">No previous chats found.</p>
        ) : (
          <ul className="conv-list chat-history-list">
            {sessions.map((s) => {
              const current = activeSessionId !== undefined ? s.id === activeSessionId : s.is_current === true;
              return (
                <li key={s.id} className={`conv-row${current ? ' current' : ''}`}>
                  <label className="session-check">
                    <input type="checkbox" aria-label={`Select ${label(s)}`} checked={selected.has(s.id)}
                      disabled={blocked} onChange={(e) => toggle(s.id, e.target.checked)} />
                  </label>
                  <button className={`conv-item${current ? ' active' : ''}`} disabled={blocked}
                    onClick={() => onOpen(s.id)}>
                    <span className="conv-preview">{label(s)}</span>
                    <span className="conv-meta">{formatDate(s.date)} · {s.message_count ?? 0} messages{s.user_message_count > 0 ? ` · ${s.user_message_count} user` : ''}</span>
                    {current && <span className="conv-meta session-current">Current chat</span>}
                    {s.session_description && <span className="conv-meta session-description">{s.session_description}</span>}
                    {s.last_model && <span className="conv-meta session-model">Last recorded model: {s.last_model}</span>}
                    {s.parent_session && <span className="conv-meta">Branched at message #{(s.fork_index ?? 0) + 1}</span>}
                  </button>
                  <div className="session-row-actions">
                    <button type="button" className="icon-btn" aria-label="Edit name & description"
                      title="Edit name & description" disabled={blocked} onClick={() => setEditing(s)}><IconEdit size={18} /></button>
                    <button type="button" className="icon-btn conv-delete" aria-label="Delete chat"
                      title="Delete chat" disabled={blocked} onClick={() => setPending([s])}><IconTrash size={18} /></button>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
        <div className="session-dialog-actions">
          <button className="link-btn session-text-action" disabled={busy || pending !== null || editing !== null || transferBusy} onClick={onClose}>Close</button>
        </div>
      </div>
      {pending && (
        <ConfirmDialog
          title={pending.length === 1 ? 'Delete Chat?' : `Delete ${pending.length} Chats?`}
          message={pending.length === 1
            ? `This will permanently delete this chat and all its messages.\n\n"${label(pending[0])}"`
            : `This will permanently delete the ${pending.length} selected chats and all their messages.`}
          confirmLabel="Delete"
          danger
          onConfirm={() => {
            const ids = pending.map((s) => s.id);
            setPending(null);
            void mutate(async () => {
              await onDelete(ids);
              setSelected((previous) => new Set([...previous].filter((id) => !ids.includes(id))));
            });
          }}
          onClose={() => setPending(null)}
        />
      )}
      {editing && <SessionMetadataDialog session={editing} onClose={() => setEditing(null)}
        onSave={(name, description) => {
          const id = editing.id;
          setEditing(null);
          void mutate(() => onRename(id, name, description));
        }} />}
    </div>
  );
}

function SessionMetadataDialog({ session, onClose, onSave }: {
  session: SessionSummary;
  onClose: () => void;
  onSave: (name: string, description: string) => void;
}) {
  const [name, setName] = useState(session.session_name ?? '');
  const [description, setDescription] = useState(session.session_description ?? '');
  return (
    <div className="drawer-backdrop center" onClick={onClose}>
      <div className="modal" role="dialog" aria-label="Edit Chat Session" onClick={(e) => e.stopPropagation()}>
        <div className="drawer-head">Edit Chat Session</div>
        <label>Session Name
          <input value={name} className="search" onChange={(e) => setName(e.target.value)} />
        </label>
        <label>Description
          <textarea value={description} onChange={(e) => setDescription(e.target.value)} />
        </label>
        <div className="modal-actions">
          <button className="ghost" onClick={onClose}>Cancel</button>
          <button className="primary" onClick={() => onSave(name.trim(), description.trim())}>Save</button>
        </div>
      </div>
    </div>
  );
}
