// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { createContext } from 'react';

// Bind modal and inline actions to the transcript that rendered them.
export const ChatSessionId = createContext<string | null>(null);
