// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { createHashRouter, RouterProvider } from 'react-router-dom';
import { AuthProvider } from './auth/AuthContext';
import { App } from './App';
import { AppErrorBoundary } from './components/AppErrorBoundary';
import { applyReadingSize, loadReadingSize } from './readingSize';
import { applyCachedTheme } from './theme/appTheme';
import { applyCachedAppearance } from './theme/appearance';
import './styles.css';

applyCachedTheme();
applyCachedAppearance();
applyReadingSize(loadReadingSize());

const router = createHashRouter([
  {
    path: '*',
    element: (
      <AppErrorBoundary>
        <AuthProvider>
          <App />
        </AuthProvider>
      </AppErrorBoundary>
    ),
  },
]);

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <RouterProvider router={router} />
  </StrictMode>,
);
