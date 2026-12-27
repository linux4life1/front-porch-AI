// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState } from 'react';
import { api } from '../../api/client';
import type { LibGroup } from '../../hooks/useLibrary';

type Target = { id: string; groupId?: string };
type Result = { name: string; status: 'changed' | 'unchanged' | 'unsupported' | 'failed' };
export type TypeSelection = { targets: Target[]; hidden: number; cards: number };

export function typeSelection(ids: Set<string>, groups: LibGroup[], visible: { id: string }[]): TypeSelection {
  const rosters = new Map(groups.map(g => [g.id, g.members]));
  const shown = new Set(visible.map(c => c.id));
  const targets: Target[] = [];
  let hidden = 0;
  let cards = 0;
  for (const id of ids) {
    if (!shown.has(id)) hidden++;
    const members = rosters.get(id);
    if (members?.length) {
      for (const member of members) targets.push({ id: member.id, groupId: id });
    } else if (members || id.startsWith('group_')) {
      return { targets: [], hidden: 0, cards: 0 };
    } else {
      targets.push({ id });
      cards++;
    }
  }
  return { targets, hidden, cards };
}

export function BulkCardTypeDialog({ selection, onClose, onSaved }: {
  selection: TypeSelection;
  onClose: () => void;
  onSaved: (complete: boolean) => void;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const submitted = useRef(false);
  const [type, setType] = useState('');
  const [progress, setProgress] = useState<number | null>(null);
  const [results, setResults] = useState<Result[]>([]);
  const [error, setError] = useState('');
  const { targets, cards, hidden } = selection;
  const members = targets.length - cards;
  const scope = [
    cards && `${cards} library ${cards === 1 ? 'card' : 'cards'}`,
    members && `${members} private group ${members === 1 ? 'member' : 'members'}`,
  ].filter(Boolean).join(' and ');
  const issues = results.filter(r => r.status === 'failed' || r.status === 'unsupported');
  const busy = progress !== null;
  const finished = Boolean(results.length || error);

  useEffect(() => {
    const el = dialog.current!;
    el.showModal();
    return () => el.close();
  }, []);

  async function apply() {
    if (!type || submitted.current) return;
    submitted.current = true;
    setProgress(0);
    const saved: Result[] = [];
    try {
      // Bound the request size and keep progress visible on big libraries.
      for (let i = 0; i < targets.length; i += 20) {
        const batch = targets.slice(i, i + 20);
        const response = await api.post<{ results: Result[] }>('/api/characters/bulk-type', {
          cardType: type.toLowerCase(), targets: batch,
        });
        saved.push(...response.results);
        setProgress(saved.length);
      }
      onSaved(saved.every(r => r.status === 'changed' || r.status === 'unchanged'));
    } catch {
      setError('Could not finish. Check the selected cards and try again.');
      onSaved(false);
    } finally {
      setResults(saved);
      setProgress(null);
    }
  }

  return (
    <dialog className="modal bulk-card-type" ref={dialog} aria-labelledby="bulk-type-title"
      onCancel={e => { e.preventDefault(); if (!busy) onClose(); }}>
      <div className="drawer-head" id="bulk-type-title">Change card type</div>
      {busy ? (
        <>
          <div role="status">Changing card type… {progress} of {targets.length}</div>
          <progress value={progress} max={targets.length} aria-label="Cards processed" />
        </>
      ) : finished ? (
        <>
          {error && <div role="alert">{error}</div>}
          {results.length > 0 && (
            <p className="dialog-msg" role="status">
              {results.filter(r => r.status === 'changed').length} changed to {type} · {results.filter(r => r.status === 'unchanged').length} already {type} · {issues.length} skipped
            </p>
          )}
          {issues.map((r, i) => (
            <p key={i} className="dialog-msg">{r.name} — {r.status === 'unsupported' ? 'unsupported type or instructions' : 'could not read or save'}</p>
          ))}
          <div className="modal-actions"><button className="primary" onClick={onClose}>Done</button></div>
        </>
      ) : (
        <>
          {!targets.length ? <p role="alert">Could not load the selection. Refresh the library and try again.</p> : (
            <>
              <strong>{scope}</strong>
              {hidden > 0 && <p className="muted dialog-msg">Includes {hidden} hidden by your search, filter or folder.</p>}
              {members > 0 && <p className="muted dialog-msg">Group members change only in their group.</p>}
              <label>New card type
                <select className="sort-select" value={type} onChange={e => setType(e.target.value)}>
                  <option disabled value="">Choose a type</option>
                  <option>Character</option>
                  <option>Scenario</option>
                  <option>Bot</option>
                </select>
              </label>
              {members > 0 && type === 'Scenario' && (
                <p className="muted dialog-msg">In Player mode, mention or select a Scenario member to have them speak.</p>
              )}
              <p className="muted dialog-msg">New chats use the new type. Existing chats stay the same. Each card keeps its text and instructions, including in exports.</p>
            </>
          )}
          <div className="modal-actions">
            <button className="ghost" onClick={onClose}>Cancel</button>
            {targets.length > 0 && <button className="primary" disabled={!type} onClick={apply}>{type ? `Change to ${type}` : 'Change type'}</button>}
          </div>
        </>
      )}
    </dialog>
  );
}
