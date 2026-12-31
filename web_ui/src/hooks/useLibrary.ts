// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Library state + actions for the Characters page. Owns the data (characters /
// folders / groups), the current-folder URL param, search, and the web-local
// view prefs (sort, search scope, grid size — the settings API does not carry
// desktop sort_mode), multi-select state, and every write action —
// each a thin call to the Dart web server which delegates to the same desktop
// services (FolderService / CharacterRepository / V2CardService / GroupCard*).
// The page + components stay presentational so no file exceeds the size cap.

import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { ChatSocket } from '../api/ws';
import {
  loadLibraryScope,
  loadLibrarySort,
  saveLibraryScope,
  saveLibrarySort,
  type LibraryScope,
} from '../libraryView';
import type { CardType } from '../components/ScenarioCardTypeField';
import { useLibraryActions } from './useLibrary.actions';

export interface LibChar {
  id: string;
  name: string;
  cardType?: CardType;
  /** Library label under the name ('' = none). Absent on older apps. */
  title?: string;
  tags: string[];
  hasAvatar: boolean;
  /** The picture is only the flat colour a card made without a portrait
   *  carries; the grid draws its placeholder instead. Absent on older apps. */
  placeholderPortrait?: boolean;
  /** Avatar file mtime — cache-busts the thumbnail URL when the picture changes. */
  avatarVersion?: number;
  messageCount: number;
  folderId: string;
}
export interface LibFolder {
  id: string;
  name: string;
  parentId?: string;
  /** Characters and groups inside, subfolders included (absent on older apps). */
  characterCount?: number;
  groupCount?: number;
  /** The folder's DIRECT members — what its tile's line shows, matching
   *  the desktop tile. `characterCount`/`groupCount` stay recursive for
   *  the Delete Folder dialog, which counts what the delete sweeps. */
  directCharacterCount?: number;
  directGroupCount?: number;
  /** Up to 4 member portraits for the tile's montage — the desktop
   *  folder_grid_card's 2×2 preview (drift ledger #4). Absent on older apps. */
  preview?: LibGroupMember[];
}
export interface LibGroupMember {
  id: string;
  name: string;
  hasAvatar: boolean;
  /** The member's picture is only the flat no-portrait colour; the tile
   *  draws the initial instead. Absent on older apps. */
  placeholderPortrait?: boolean;
  /** Avatar file mtime — cache-busts the thumbnail URL when the picture changes. */
  avatarVersion?: number;
}
export interface LibGroup {
  id: string;
  name: string;
  /** Owning folder id, '' at the root — groups folder like characters now. */
  folderId: string;
  memberCount: number;
  members: LibGroupMember[];
}

export type SearchScope = LibraryScope;

const GRID_MIN_KEY = 'fpai.lib.gridMin';
const GRID_MIN_DEFAULT = 150;

export function useLibrary() {
  const navigate = useNavigate();
  const [chars, setChars] = useState<LibChar[]>([]);
  const [folders, setFolders] = useState<LibFolder[]>([]);
  const [groups, setGroups] = useState<LibGroup[]>([]);

  const [searchParams, setSearchParams] = useSearchParams();
  const folderId = searchParams.get('folder');
  const setFolderId = useCallback(
    (id: string | null) =>
      setSearchParams((prev) => {
        const next = new URLSearchParams(prev);
        if (id) next.set('folder', id);
        else next.delete('folder');
        return next;
      }),
    [setSearchParams],
  );

  const [search, setSearch] = useState('');
  const [sort, setSortState] = useState(loadLibrarySort);
  const setSort = useCallback((v: string) => {
    setSortState(saveLibrarySort(v));
  }, []);
  const [scope, setScopeState] = useState<SearchScope>(loadLibraryScope);
  const setScope = useCallback((v: SearchScope) => {
    setScopeState(saveLibraryScope(v));
  }, []);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [importing, setImporting] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);
  const reload = useCallback(() => setReloadKey((k) => k + 1), []);
  // A library_changed echo can arrive after a local save has already
  // reloaded. Keep the current grid usable while refreshing the same query.
  const [refreshKey, setRefreshKey] = useState(0);

  const [gridMin, setGridMinState] = useState<number>(() => {
    try {
      const v = Number(localStorage.getItem(GRID_MIN_KEY));
      return Number.isFinite(v) && v >= 110 && v <= 320 ? v : GRID_MIN_DEFAULT;
    } catch {
      return GRID_MIN_DEFAULT;
    }
  });
  const setGridMin = useCallback((v: number) => {
    setGridMinState(v);
    try {
      localStorage.setItem(GRID_MIN_KEY, String(v));
    } catch {
      /* storage full / disabled — card size just won't persist */
    }
  }, []);

  const [selecting, setSelecting] = useState(false);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const toggleSelect = useCallback((id: string) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  }, []);
  const [organizing, setOrganizing] = useState(false);
  const startSelecting = useCallback(() => {
    setSelecting(true);
    setOrganizing(false);
    setSelectedIds(new Set());
  }, []);
  const startOrganizing = useCallback(() => {
    setSelecting(true);
    setOrganizing(true);
    setSelectedIds(new Set());
  }, []);
  const cancelSelecting = useCallback(() => {
    setSelecting(false);
    setOrganizing(false);
    setSelectedIds(new Set());
  }, []);
  /** Select all adds what the grid shows and keeps the rest; select none clears. */
  const selectAll = useCallback((ids: string[]) => {
    setSelecting(true);
    setSelectedIds((prev) => new Set([...prev, ...ids]));
  }, []);
  const selectNone = useCallback(() => setSelectedIds(new Set()), []);

  const [cardTypeFilter, setCardTypeFilter] = useState<CardType | ''>('');
  const filtered = useMemo(() => cardTypeFilter
    ? chars.filter(c => (c.cardType ?? 'character') === cardTypeFilter)
    : chars, [chars, cardTypeFilter]);
  const searching = search.trim().length > 0 || cardTypeFilter !== '';
  const activeScope = searching ? scope : 'currentFolder';

  // Group members and folder scope are part of the selection snapshot too.
  const [loadedRoster, setLoadedRoster] = useState<number>();
  useEffect(() => {
    let cancelled = false;
    Promise.all([
      api.get<{ folders: LibFolder[] }>('/api/folders'),
      api.get<{ groups: LibGroup[] }>('/api/groups'),
    ]).then(([folderList, groupList]) => {
      if (cancelled) return;
      setFolders(folderList.folders);
      setGroups(groupList.groups);
      setLoadedRoster(reloadKey);
    }).catch(() => {
      if (!cancelled) setError('Could not load groups or folders. Refresh the library and try again.');
    });
    return () => { cancelled = true; };
  }, [reloadKey, refreshKey]);

  const [searchTerm, setSearchTerm] = useState('');
  // Select all must never act on the previous query during the debounce
  // or when the new folder's results have not arrived yet.
  const [loadedFilter, setLoadedFilter] = useState<{ term: string; folderId: string | null; scope: SearchScope; sort: string; reloadKey: number }>();
  const filterPending = loadedFilter?.term !== search.trim() || loadedFilter.folderId !== folderId
    || loadedFilter.scope !== activeScope || loadedFilter.sort !== sort || loadedFilter.reloadKey !== reloadKey;
  useEffect(() => {
    const timer = setTimeout(() => setSearchTerm(search), 250);
    return () => clearTimeout(timer);
  }, [search]);

  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    const params = new URLSearchParams();
    const term = searchTerm.trim();
    if (term) params.set('search', term);
    if (folderId) params.set('folder', folderId);
    if (sort !== 'name') params.set('sort', sort);
    if (activeScope !== 'currentFolder') params.set('scope', activeScope);
    api
      .get<LibChar[]>(`/api/characters?${params.toString()}`)
      .then((r) => {
        if (cancelled) return;
        setChars(r);
        setLoadedFilter({ term, folderId, scope: activeScope, sort, reloadKey });
      })
      .catch((e) => {
        if (!cancelled) setError(e instanceof Error ? e.message : 'Failed to load characters');
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => {
      cancelled = true;
    };
  }, [folderId, searchTerm, sort, activeScope, reloadKey, refreshKey]);

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    const socket = new ChatSocket((e) => {
      if (e.event === 'library_changed') {
        if (timer) clearTimeout(timer);
        timer = setTimeout(() => setRefreshKey((k) => k + 1), 400);
      } else if (e.event === 'connected') {
        if (timer) clearTimeout(timer);
        reload();
      }
    });
    socket.connect();
    return () => {
      if (timer) clearTimeout(timer);
      socket.close();
    };
  }, [reload]);

  const subfolders = useMemo(
    () => folders.filter((f) => (f.parentId ?? null) === folderId),
    [folders, folderId],
  );

  const trail = useMemo(() => {
    const byId = new Map(folders.map((f) => [f.id, f]));
    const out: LibFolder[] = [];
    let cur = folderId ? byId.get(folderId) : undefined;
    while (cur) {
      out.unshift(cur);
      cur = cur.parentId ? byId.get(cur.parentId) : undefined;
    }
    return out;
  }, [folders, folderId]);

  const openCharacter = useCallback(
    async (c: LibChar) => {
      navigate('/chat?opening=1');
      try {
        await api.post('/api/chat/select', { characterId: c.id });
        navigate('/chat', { replace: true });
      } catch (e) {
        navigate('/', { replace: true });
        setError(e instanceof Error ? e.message : 'Could not open chat');
      }
    },
    [navigate],
  );
  const openGroup = useCallback(
    async (g: LibGroup) => {
      navigate('/chat?opening=1');
      try {
        await api.post('/api/chat/select-group', { groupId: g.id });
        navigate('/chat', { replace: true });
      } catch (e) {
        navigate('/', { replace: true });
        setError(e instanceof Error ? e.message : 'Could not open group');
      }
    },
    [navigate],
  );
  const editCharacter = useCallback((id: string) => navigate(`/edit/${id}`), [navigate]);

  /** The personas offered by "Start new chat" step 2 (id/label/active). */
  const loadPersonas = useCallback(
    () =>
      api
        .get<{ personas: { id: string; label: string; name: string; active: boolean }[] }>(
          '/api/personas',
        )
        .then((r) => r.personas)
        .catch(() => []),
    [],
  );

  /** Open a FRESH chat with a character or group under [personaId]. One
   *  server call — the desktop-shared ordering (enter, apply persona, then new
   *  session) lives in ChatService, not here. */
  const startFreshChat = useCallback(
    async (target: { characterId?: string; groupId?: string }, personaId: string) => {
      navigate('/chat?opening=1');
      try {
        await api.post('/api/chat/start-fresh', { ...target, personaId });
        navigate('/chat', { replace: true });
      } catch (e) {
        navigate('/', { replace: true });
        setError(e instanceof Error ? e.message : 'Could not start the chat');
      }
    },
    [navigate],
  );

  const {
    createFolder,
    renameFolder,
    deleteFolder,
    deleteFolderDeep,
    duplicateCharacter,
    duplicateGroup,
    deleteCharacter,
    exportPng,
    exportJson,
    moveToFolder,
    bulkDelete,
    deleteGroup,
    exportGroupPng,
    extractGroup,
    importFiles,
    nameCollision,
    resolveNameCollision,
    personaPick,
    resolvePersonaPick,
  } = useLibraryActions({
    folderId,
    setFolderId,
    reload,
    setError,
    setChars,
    setGroups,
    setImporting,
    cancelSelecting,
  });

  return {
    chars: filtered,
    cardTypeFilter,
    setCardTypeFilter,
    folders,
    groups,
    subfolders,
    trail,
    folderId,
    setFolderId,
    search,
    setSearch,
    sort,
    setSort,
    scope,
    setScope,
    searching,
    gridMin,
    setGridMin,
    loading: (loading && filterPending) || searchTerm.trim() !== search.trim(),
    selectionPending: filterPending || loadedRoster !== reloadKey,
    reload,
    error,
    setError,
    importing,
    selecting,
    selectedIds,
    toggleSelect,
    organizing,
    startSelecting,
    startOrganizing,
    selectAll,
    selectNone,
    cancelSelecting,
    openCharacter,
    openGroup,
    editCharacter,
    loadPersonas,
    startFreshChat,
    createFolder,
    renameFolder,
    deleteFolder,
    deleteFolderDeep,
    duplicateCharacter,
    duplicateGroup,
    deleteCharacter,
    exportPng,
    exportJson,
    moveToFolder,
    bulkDelete,
    deleteGroup,
    exportGroupPng,
    extractGroup,
    importFiles,
    nameCollision,
    resolveNameCollision,
    personaPick,
    resolvePersonaPick,
  };
}
