// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { ChatPackageBar } from './ChatPackageBar';
import { SessionHistoryDialog, type SessionSummary } from './SessionHistoryDialog';

export type { SessionSummary } from './SessionHistoryDialog';

export function ConversationsDrawer({
  sessions, loading, activeSessionId, onLoad, onNew, onDelete, onRename,
  onClose, exportTitle, canExport, canImport, onImported,
}: {
  sessions: SessionSummary[];
  loading: boolean;
  activeSessionId: string | null;
  onLoad: (id: string) => void;
  onNew: () => void;
  onDelete: (ids: string[]) => Promise<void>;
  onRename: (id: string, name: string, description: string) => Promise<void>;
  onClose: () => void;
  exportTitle: string;
  canExport: boolean;
  canImport: boolean;
  onImported: (message: string) => void;
}) {
  return <SessionHistoryDialog
    title="Manage Chats"
    newLabel="+ New chat"
    sessions={sessions}
    loading={loading}
    activeSessionId={activeSessionId}
    onOpen={onLoad}
    onNew={onNew}
    onDelete={onDelete}
    onRename={onRename}
    onClose={onClose}
    extra={<ChatPackageBar title={exportTitle} canExport={canExport} canImport={canImport} onImported={onImported} />}
  />;
}
