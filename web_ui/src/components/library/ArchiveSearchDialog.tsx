// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState, type FormEvent, type CSSProperties } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../../api/client';
import { IconArchiveGroup, IconArchiveSearch, IconChevronRight, IconUser } from '../chatLineIcons';
import { archiveSnippetParts, scanArchivePage, type SearchChunk } from './archiveSearchPaging';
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
type Page = SearchChunk<Hit>;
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
  const [exhausted, setExhausted] = useState(false);
  const [cancelled, setCancelled] = useState(false);
  const [scanned, setScanned] = useState(0);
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
    setExhausted(false);
    setCancelled(false);
    setScanned(0);
    setError('');
  };

  const canSearch = query.trim().length > 0 && query.trim().length <= queryLimit && !searching && !opening;
  const search = async (more = false) => {
    if (!canSearch || busy.current || (more && cursor == null)) return;
    busy.current = true;
    const mine = ++epoch.current;
    const active = () => mine === epoch.current;
    setSearching(true);
    setSearched(true);
    setExhausted(false);
    setCancelled(false);
    setError('');
    if (!more) {
      setHits([]);
      setCursor(null);
      setScanned(0);
    }
    const chosen = owners.find((o) => keyOf(o) === owner);
    try {
      await scanArchivePage<Hit>(
        (before, limit) => api.post<Page>('/api/chat/archive-search', {
          query,
          ownerKind: chosen?.kind,
          ownerId: chosen?.id,
          before,
          limit,
        }, { timeoutMs: 30_000 }),
        active,
        (page) => {
          setHits((old) => [...old, ...page.hits]);
          setCursor(page.nextCursor);
          setExhausted(page.nextCursor == null);
          setScanned((old) => old + page.scanned);
        },
        more ? cursor : null,
      );
    } catch {
      if (active()) setError('Could not search saved chats. Try again.');
    } finally {
      if (active()) {
        busy.current = false;
        setSearching(false);
      }
    }
  };

  const cancelSearch = () => {
    epoch.current++;
    busy.current = false;
    setSearching(false);
    setCancelled(true);
  };

  const emptyText = !searched ? 'Enter a keyword or phrase to search saved chats.'
    : searching ? 'Searching saved messages…'
    : exhausted ? 'No matching messages.'
    : cancelled ? (cursor == null ? 'Search cancelled. Search again to restart.' : 'Search cancelled. Continue with Search older messages.')
    : 'Search stopped. Try again.';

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

  const desiredHeight = hits.length === 0
    ? (searching ? 280 : 230)
    : 220 + Math.min(hits.length, 4) * 92 + (searching || cursor != null ? 42 : 0);
  const dialogHeight = Math.min(desiredHeight, 500) + 148;

  const label = (o: Owner) => {
    const kind = o.kind === 'group' ? 'Group' : 'Character';
    const duplicate = owners.filter((p) => p.name === o.name && p.kind === o.kind).length > 1;
    return `${o.name} · ${kind}${duplicate ? ` · ${o.id.slice(-8)}` : ''}`;
  };

  return (
    <div className="drawer-backdrop center" onClick={(e) => { if (e.target === e.currentTarget && !opening) onClose(); }}>
      <div ref={dialogRef} className={`modal archive-search${hits.length ? ' has-results' : ''}`} style={{ '--archive-dialog-height': `${dialogHeight}px` } as CSSProperties} role="dialog" aria-modal="true" aria-labelledby="archive-search-title">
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
        {opening && <p role="status">Opening chat…</p>}
        {searching && <div className="archive-search-progress">
          <div><span role="status">Searching… · {scanned} messages checked</span><button type="button" className="ghost archive-search-close" onClick={cancelSearch}>Cancel</button></div>
          <progress aria-label="Searching saved messages" />
        </div>}
        {cancelled && hits.length > 0 && <p role="status">Search cancelled · {scanned} messages checked</p>}
        {searched && <p className="archive-search-count" aria-live="polite">{hits.length} {hits.length === 1 ? 'message' : 'messages'} found{exhausted ? '' : ' so far'}</p>}
        <div className="archive-search-list">
          {hits.length === 0 ? (
            <p className="muted">{emptyText}</p>
          ) : (
            <ul className="conv-list">
              {hits.map((hit) => (
                <li key={hit.messageId}>
                  <button disabled={opening || searching} className="ghost conv-item" onClick={() => { void open(hit); }}>
                    <span className="archive-search-owner-icon" aria-hidden>
                      {hit.owner.kind === 'group' ? <IconArchiveGroup size={22} /> : <IconUser size={22} />}
                    </span>
                    <span className="archive-search-result-copy">
                      <span className="archive-search-result-title">
                        <span className="conv-preview">{hit.owner.name} · {hit.sessionName}</span>
                        <span className="archive-search-kind">{hit.owner.kind === 'group' ? 'Group' : 'Character'}</span>
                      </span>
                      <span className="archive-search-snippet"><span className="archive-search-date">{hit.sessionDate}</span> · {hit.sender}: {archiveSnippetParts(hit.snippet, query).map((part, index) =>
                        part.matched ? <mark className="archive-search-hit" key={index}>{part.text}</mark> : <span key={index}>{part.text}</span>
                      )}</span>
                    </span>
                    <IconChevronRight size={18} />
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>
        {cursor != null && !searching && <button className="ghost" disabled={opening} onClick={() => { void search(true); }}>Search older messages</button>}
        <div className="modal-actions"><button className="ghost archive-search-close" disabled={opening} onClick={onClose}>Close</button></div>
      </div>
    </div>
  );
}
