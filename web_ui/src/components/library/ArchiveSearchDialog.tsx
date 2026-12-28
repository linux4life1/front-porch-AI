// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../../api/client';
import { IconArchiveSearch, IconChevronRight } from '../chatLineIcons';
import './archiveSearch.css';

type Owner = { id: string; name: string; kind: 'character' | 'group' };
type Hit = {
  messageId: string;
  sessionId: string;
  sessionName: string;
  sessionDate: string;
  owner: Owner;
  sender: string;
  snippet: string;
};
type Page = { hits: Hit[]; nextCursor: number | null };
const keyOf = (o: Owner) => `${o.kind}:${o.id}`;
const queryLimit = 200;

export function ArchiveSearchDialog({ onClose }: { onClose: () => void }) {
  const navigate = useNavigate();
  const [owners, setOwners] = useState<Owner[]>([]);
  const [owner, setOwner] = useState('');
  const [query, setQuery] = useState('');
  const [hits, setHits] = useState<Hit[]>([]);
  const [cursor, setCursor] = useState<number | null>(null);
  const [loadingOwners, setLoadingOwners] = useState(true);
  const [searching, setSearching] = useState(false);
  const [searched, setSearched] = useState(false);
  const [opening, setOpening] = useState(false);
  const [error, setError] = useState('');
  const dialogRef = useRef<HTMLDivElement>(null);
  const epoch = useRef(0);
  const busy = useRef(false);

  useEffect(() => {
    let alive = true;
    const generation = epoch;
    void api.get<{ owners: Owner[] }>('/api/chat/archive-search/owners').then((r) => {
      if (alive) setOwners(r.owners);
    }).catch(() => {
      if (alive) setError('Could not load conversation filters. You can still search all chats.');
    }).finally(() => {
      if (alive) setLoadingOwners(false);
    });
    return () => { alive = false; generation.current++; };
  }, []);

  useEffect(() => {
    const listen = (event: KeyboardEvent) => {
      if (event.key === 'Tab') {
        const controls = [...(dialogRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), input:not([disabled]), select:not([disabled])') ?? [])];
        const first = controls[0];
        const last = controls[controls.length - 1];
        if (event.shiftKey && document.activeElement === first && last) {
          event.preventDefault();
          last.focus();
        } else if (!event.shiftKey && document.activeElement === last && first) {
          event.preventDefault();
          first.focus();
        }
      }
      if (event.key === 'Escape' && !opening) {
        event.stopPropagation();
        onClose();
      }
    };
    document.addEventListener('keydown', listen);
    return () => document.removeEventListener('keydown', listen);
  }, [opening, onClose]);

  const clear = () => {
    epoch.current++;
    busy.current = false;
    setHits([]);
    setCursor(null);
    setSearching(false);
    setSearched(false);
    setError('');
  };

  const canSearch = query.trim().length > 0 && query.trim().length <= queryLimit && !searching && !opening;
  const search = async (more = false) => {
    if (!canSearch || busy.current || (more && cursor == null)) return;
    busy.current = true;
    const mine = ++epoch.current;
    setSearching(true);
    setError('');
    if (!more) {
      setHits([]);
      setCursor(null);
    }
    const chosen = owners.find((o) => keyOf(o) === owner);
    try {
      const page = await api.post<Page>('/api/chat/archive-search', {
        query,
        ownerKind: chosen?.kind,
        ownerId: chosen?.id,
        before: more ? cursor : null,
      }, { timeoutMs: 30_000 });
      if (mine !== epoch.current) return;
      setHits((old) => [...old, ...page.hits]);
      setCursor(page.nextCursor);
      setSearched(true);
    } catch {
      if (mine === epoch.current) setError('Could not search saved chats. Try again.');
    } finally {
      if (mine === epoch.current) {
        busy.current = false;
        setSearching(false);
      }
    }
  };

  const submit = (event: FormEvent) => {
    event.preventDefault();
    void search();
  };

  const open = async (hit: Hit) => {
    if (busy.current) return;
    busy.current = true;
    setOpening(true);
    setError('');
    const lookup = () => api.post<{ index: number }>('/api/chat/archive-search/index', {
      sessionId: hit.sessionId, messageId: hit.messageId,
    }, { timeoutMs: 30_000 });
    try {
      // Resolve the saved ID again, not the possibly outdated list position.
      await lookup();
      if (hit.owner.kind === 'group') {
        await api.post('/api/chat/select-group', { groupId: hit.owner.id });
      } else {
        await api.post('/api/chat/select', { characterId: hit.owner.id });
      }
      const session = await api.post<{ sessionId: string }>('/api/chat/session', { sessionId: hit.sessionId });
      if (session.sessionId !== hit.sessionId) throw new Error('Saved chat is no longer available.');
      const { index } = await lookup();
      onClose();
      navigate('/chat', { state: { archiveJump: { sessionId: hit.sessionId, index } } });
    } catch {
      setError('Could not open this saved message. It may have been deleted or changed.');
    } finally {
      busy.current = false;
      setOpening(false);
    }
  };

  const label = (o: Owner) => {
    const kind = o.kind === 'group' ? 'Group' : 'Character';
    const duplicate = owners.filter((p) => p.name === o.name && p.kind === o.kind).length > 1;
    return `${o.name} · ${kind}${duplicate ? ` · ${o.id.slice(-8)}` : ''}`;
  };

  return (
    <div className="drawer-backdrop center" onClick={(e) => { if (e.target === e.currentTarget && !opening) onClose(); }}>
      <div ref={dialogRef} className="modal archive-search" role="dialog" aria-modal="true" aria-labelledby="archive-search-title">
        <div className="drawer-head">
          <span id="archive-search-title"><IconArchiveSearch size={20} /> Search chats</span>
        </div>
        <form className="archive-search-form" onSubmit={submit}>
          <label>
            Keyword or exact phrase
            <input autoFocus className="search" value={query} disabled={opening}
              placeholder="Search saved messages…" onChange={(e) => { setQuery(e.target.value); clear(); }} />
          </label>
          <div className="archive-search-filter">
            <label>
              Conversation owner
              <select value={owner} disabled={loadingOwners || opening} onChange={(e) => { setOwner(e.target.value); clear(); }}>
                <option value="">All chats</option>
                {owners.map((o) => <option key={keyOf(o)} value={keyOf(o)}>{label(o)}</option>)}
              </select>
            </label>
            <button type="submit" className="primary" disabled={!canSearch}>Search</button>
          </div>
        </form>
        <p className="archive-search-caption muted">Saved messages only · Case insensitive · Local archive</p>
        {query.trim().length > queryLimit && <p role="alert">Enter at most {queryLimit} characters.</p>}
        {error && <p role="alert">{error}</p>}
        {(searching || opening) && <p role="status">{opening ? 'Opening chat…' : 'Searching…'}</p>}
        {searched && <p aria-live="polite">{hits.length} {hits.length === 1 ? 'message' : 'messages'} found{cursor == null ? '' : ' so far'}</p>}
        <div className="archive-search-list">
          {hits.length === 0 ? (
            <p className="muted">{searched ? (cursor == null ? 'No matching messages.' : 'No matches in this batch. Search older messages.') : 'Enter a keyword or phrase to search saved chats.'}</p>
          ) : (
            <ul className="conv-list">
              {hits.map((hit) => (
                <li key={hit.messageId}>
                  <button disabled={opening || searching} className="ghost conv-item" onClick={() => { void open(hit); }}>
                    <span className="archive-search-result-copy">
                      <span className="conv-preview">{hit.owner.name} · {hit.sessionName}</span>
                      <span className="archive-search-snippet"><span className="archive-search-date">{hit.sessionDate}</span> · {hit.sender}: {hit.snippet}</span>
                    </span>
                    <IconChevronRight size={18} />
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>
        {cursor != null && <button className="ghost" disabled={searching || opening} onClick={() => { void search(true); }}>Search older messages</button>}
        <div className="modal-actions"><button className="ghost archive-search-close" disabled={opening} onClick={onClose}>Close</button></div>
      </div>
    </div>
  );
}
