// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Journal diary timeline — web mirror of the desktop Journal dialog
// (audit P2.12). Cards with pin/edit/retire, plant, check-now, and the
// review-first banner. Group-aware via focused participant id.

import { useCallback, useEffect, useRef, useState } from 'react';
import { api } from '../api/client';
import { editorOwner, type EditorOwner } from '../editorOwner';
import { JournalReviewModal } from './JournalReviewModal';
import { ExpandableText } from './ExpandableText';
import { confirmDiscard, UnsavedPrompt } from '../hooks/useUnsavedChanges';

export interface JournalCard {
  id: string;
  content: string;
  category: string;
  feeling?: string | null;
  intensity?: string | null;
  pinned: boolean;
  heat: number;
  storyDay?: number | null;
  receipts: number[];
  sourcesHidden?: boolean;
}
interface JournalData {
  name: string;
  ownerId: string;
  passRunning: boolean;
  reviewPending?: number;
  restoreSession?: string;
  cards: JournalCard[];
}

const CATEGORIES = ['about_user', 'about_us', 'moment', 'promise'];

function CardEditor({
  title,
  initialText = '',
  initialCategory = 'moment',
  initialFeeling = '',
  showCategory = true,
  onSave,
  onClose,
}: {
  title: string;
  initialText?: string;
  initialCategory?: string;
  initialFeeling?: string;
  showCategory?: boolean;
  onSave: (text: string, category: string, feeling: string) => void;
  onClose: () => void;
}) {
  const startCategory = CATEGORIES.includes(initialCategory) ? initialCategory : 'moment';
  const [text, setText] = useState(initialText);
  const [category, setCategory] = useState(startCategory);
  const [feeling, setFeeling] = useState(initialFeeling);
  const dirty =
    text !== initialText || category !== startCategory || feeling !== initialFeeling;
  const dismiss = () => {
    if (confirmDiscard(dirty)) onClose();
  };
  return (
    <div className="drawer-backdrop center" onClick={dismiss}>
      <UnsavedPrompt dirty={dirty} />
      <div className="modal growth-editor" onClick={(e) => e.stopPropagation()}>
        <div className="drawer-head">
          <span>{title}</span>
          <button className="link-btn" onClick={dismiss}>Close</button>
        </div>
        <textarea
          rows={3}
          autoFocus
          maxLength={400}
          placeholder='One memory in their words — "I left my keys on the hall table."'
          value={text}
          onChange={(e) => setText(e.target.value)}
        />
        {showCategory && (
          <div className="growth-cat-row">
            {CATEGORIES.map((c) => (
              <button
                key={c}
                className={`growth-chip selectable cat-${c}${category === c ? ' selected' : ''}`}
                onClick={() => setCategory(c)}
              >
                {c.replace('_', ' ')}
              </button>
            ))}
          </div>
        )}
        <label className="field" style={{ marginTop: 8 }}>
          <span className="muted small">Feeling (optional)</span>
          <input
            value={feeling}
            onChange={(e) => setFeeling(e.target.value)}
            placeholder="warm, wistful, proud…"
          />
        </label>
        <div className="modal-actions">
          <button onClick={dismiss}>Cancel</button>
          <button
            className="primary"
            disabled={!text.trim()}
            onClick={() => onSave(text.trim(), category, feeling.trim())}
          >
            Save
          </button>
        </div>
      </div>
    </div>
  );
}

export function JournalPanel({
  focusedId,
  reloadKey,
  onJumpToMessage,
}: {
  focusedId?: string | null;
  reloadKey: number;
  /** Receipt tap-to-jump: the card's `From message #N` pills seek the
   *  transcript, as the desktop diary's source lines do. */
  onJumpToMessage?: (index: number) => void;
}) {
  const [d, setD] = useState<JournalData | null>(null);
  const [loadedFor, setLoadedFor] = useState('');
  const [sourceError, setSourceError] = useState(false);
  const [showReview, setShowReview] = useState(false);
  const [editor, setEditor] = useState<
    | { mode: 'plant'; owner: EditorOwner }
    | { mode: 'edit'; card: JournalCard; owner: EditorOwner }
    | null
  >(null);

  const q = focusedId ? `?participant=${encodeURIComponent(focusedId)}` : '';

  const active = useRef(q);
  const request = useRef(0);
  const load = useCallback(async () => {
    const id = ++request.current;
    try {
      const data = await api.get<JournalData>(`/api/chat/tools/journal${q}`);
      if (id === request.current && active.current === q) {
        setD(data);
        setLoadedFor(q);
      }
    } catch {
      /* no active chat */
    }
  }, [q]);

  useEffect(() => {
    if (active.current !== q) {
      active.current = q;
      // Keep the open editor mounted while the sidebar follows the
      // speaker. It owns an unsaved draft for the original participant.
      setSourceError(false);
    }
    void load();
  }, [load, q, reloadKey]);

  const act = (action: string, body: Record<string, unknown> = {}) =>
    void api
      .post<JournalData>(`/api/chat/tools/journal${q}`, { action, ...body })
      .then((data) => {
        if (active.current !== q) return;
        ++request.current;
        const card = data.cards.find((item) => item.id === body.cardId);
        setSourceError(
          (action === 'restoreOrphanedSources' && !!data.restoreSession) ||
          (action === 'setSourcesHidden' && (!card || !!card.sourcesHidden !== body.hidden)),
        );
        setD(data);
      })
      .catch(() => {
        if (active.current === q) setSourceError(action === 'setSourcesHidden' || action === 'restoreOrphanedSources');
      });

  /** Save an open editor for the member it was opened for, not the one the
   *  sidebar follows to mid-edit. The list reloads for whoever is on screen
   *  now. */
  const saveFor = (owner: EditorOwner, action: string, body: Record<string, unknown> = {}) =>
    void api
      .post<JournalData>(`/api/chat/tools/journal${owner.q}`, { action, ...body })
      .then(() => load())
      .catch(() => {});

  if (!d || !d.ownerId) return null;

  const cardRow = (c: JournalCard) => (
    <div key={c.id} className="growth-ring">
      <div className="growth-ring-top">
        <span className={`growth-chip cat-${c.category}`}>
          {c.category.replace('_', ' ')}
        </span>
        {c.pinned && <span className="growth-pin" title="Pinned — never fades">📌</span>}
        {c.feeling && <span className="muted small">{c.feeling}</span>}
        <span className="grow" />
        <button
          className="icon-btn"
          title={c.pinned ? 'Unpin' : 'Pin (never fades)'}
          onClick={() => act('pin', { cardId: c.id })}
        >
          {c.pinned ? '📍' : '📌'}
        </button>
        <button
          className="icon-btn"
          title="Edit wording"
          onClick={() => setEditor({ mode: 'edit', card: c, owner: editorOwner(d.ownerId, d.name) })}
        >
          ✏️
        </button>
        <button
          className="icon-btn"
          disabled={c.sourcesHidden}
          title={c.sourcesHidden ? 'Restore hidden source messages before retiring this memory.' : 'Retire this memory'}
          onClick={() =>
            window.confirm('Retire this memory from the journal? The conversation is untouched.') &&
            act('retire', { cardId: c.id })
          }
        >
          🗑️
        </button>
      </div>
      <ExpandableText text={c.content} lines={4} className="growth-ring-text" />
      <div className="growth-ring-meta">
        {c.storyDay != null && (
          <span className="muted small">Day {c.storyDay}</span>
        )}
        {c.receipts.slice(0, 3).map((p) => (
          <button
            key={p}
            className="growth-receipt"
            disabled={!onJumpToMessage}
            title={
              onJumpToMessage
                ? `Go to message #${p + 1}`
                : `From message #${p + 1}`
            }
            onClick={() => onJumpToMessage?.(p)}
          >
            #{p + 1}
          </button>
        ))}
        {c.receipts.length > 3 && (
          <span className="muted small">+{c.receipts.length - 3}</span>
        )}
      </div>
      {typeof c.sourcesHidden === 'boolean' && (
        <button
          className="link-btn"
          onClick={() => act('setSourcesHidden', { cardId: c.id, hidden: !c.sourcesHidden })}
        >
          {c.sourcesHidden ? 'Restore source messages for' : 'Hide source messages from'} {d.name}
        </button>
      )}
    </div>
  );

  return (
    <div className="growth-panel">
      {loadedFor === q && (
        <>
          {sourceError && <p role="alert">Could not update these sources. Wait for the turn to finish and try again.</p>}
          {d.restoreSession && (
            <button className="link-btn" onClick={() => act('restoreOrphanedSources', { session: d.restoreSession, ownerId: d.ownerId })}>
              Restore sources from removed memories for {d.name}
            </button>
          )}
          {(d.reviewPending ?? 0) > 0 && (
            <button className="growth-review-banner" onClick={() => setShowReview(true)}>
              📖 <strong>Journal updates ready</strong> — {d.reviewPending} proposal(s) waiting. Tap to review.
            </button>
          )}
          {d.cards.length === 0 && (
            <p className="muted small">
              {d.name}&apos;s journal is empty — plant a memory, or wait for the next pass.
            </p>
          )}
          {d.cards.map(cardRow)}
          <div className="tool-row growth-actions">
            <button className="small" disabled={d.passRunning} onClick={() => act('check')}>
              {d.passRunning ? 'Checking…' : 'Check now'}
            </button>
            <button className="small" onClick={() => setEditor({ mode: 'plant', owner: editorOwner(d.ownerId, d.name) })}>
              Plant a memory
            </button>
          </div>
        </>
      )}
      {editor?.mode === 'plant' && (
        <CardEditor
          title={`Plant a memory in ${editor.owner.name}'s journal`}
          onClose={() => setEditor(null)}
          onSave={(text, category, feeling) => {
            saveFor(editor.owner, 'plant', { text, category, feeling: feeling || undefined });
            setEditor(null);
          }}
        />
      )}
      {editor?.mode === 'edit' && (
        <CardEditor
          title={`Edit ${editor.owner.name}'s memory`}
          initialText={editor.card.content}
          initialCategory={editor.card.category}
          initialFeeling={editor.card.feeling ?? ''}
          showCategory={false}
          onClose={() => setEditor(null)}
          onSave={(text, _category, feeling) => {
            saveFor(editor.owner, 'edit', {
              cardId: editor.card.id,
              text,
              feeling: feeling || undefined,
            });
            setEditor(null);
          }}
        />
      )}
      {showReview && (
        <JournalReviewModal
          onClose={() => {
            setShowReview(false);
            void load();
          }}
        />
      )}
    </div>
  );
}
