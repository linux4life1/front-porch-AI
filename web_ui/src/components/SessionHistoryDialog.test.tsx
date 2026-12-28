// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { SessionHistoryDialog, type SessionSummary } from './SessionHistoryDialog';

let container: HTMLDivElement;
let root: Root;
beforeEach(() => {
  vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);
  container = document.createElement('div');
  document.body.append(container);
  root = createRoot(container);
});
afterEach(() => {
  act(() => root.unmount());
  container.remove();
  vi.unstubAllGlobals();
});

const sessions: SessionSummary[] = [
  { id: 'one', preview: 'Morning', message_count: 10, user_message_count: 5, date: '2026-12-28', last_model: 'Local Model', is_current: true },
  { id: 'two', preview: 'Evening', message_count: 8, user_message_count: 4, date: '2026-12-27' },
  { id: 'three', preview: 'Afternoon', message_count: 4, user_message_count: 2, date: '2026-12-25' },
];
const noop = () => {};
const click = (name: string) => {
  const button = [...container.querySelectorAll('button')].find((b) => b.textContent?.trim() === name)!;
  act(() => button.click());
};

test('selects precisely the confirmed chat IDs, shows only recorded model data and blocks duplicate deletion', async () => {
  let resolve!: () => void;
  const onDelete = vi.fn(() => new Promise<void>((done) => { resolve = done; }));
  const render = (rows: SessionSummary[]) => root.render(<SessionHistoryDialog
    sessions={rows} title="Manage Chats" loading={false}
    onOpen={noop} onNew={noop} onClose={noop} onDelete={onDelete} onRename={async () => {}}
  />);
  act(() => render(sessions));
  expect(container.querySelector('.conv-item.active')?.textContent).toContain('Morning');
  expect(container.textContent).toContain('Last recorded model: Local Model');
  expect(container.textContent?.match(/Last recorded model:/g)).toHaveLength(1);

  click('Select all');
  expect(container.textContent).toContain('3 selected');
  act(() => container.querySelector<HTMLInputElement>('input[aria-label="Select Evening"]')!.click());
  expect(container.textContent).toContain('2 selected');
  click('Delete selected');
  click('Cancel');
  expect(onDelete).not.toHaveBeenCalled();
  expect(container.textContent).toContain('2 selected');

  click('Delete selected');
  const confirm = [...container.querySelectorAll('button')].find((b) => b.textContent === 'Delete')!;
  act(() => { confirm.click(); confirm.click(); });
  expect(onDelete).toHaveBeenCalledExactlyOnceWith(['one', 'three']);
  const toolbarButton = [...container.querySelectorAll('button')].find((b) => b.textContent?.trim() === 'Delete selected')!;
  expect(toolbarButton.disabled).toBe(true);
  await act(async () => { render([sessions[1]]); resolve(); });
  expect(container.textContent).toContain('0 selected');
  expect(container.textContent).toContain('Evening');
  expect(container.textContent).not.toContain('Morning');
});


test('busy deletion refusal displays retry feedback and leaves the selection intact', async () => {
  const onDelete = vi.fn()
    .mockRejectedValueOnce(new Error('Wait for the current turn to finish before deleting this chat.'))
    .mockResolvedValueOnce(undefined);
  act(() => root.render(<SessionHistoryDialog
    sessions={sessions} title="Manage Chats" loading={false}
    onOpen={noop} onNew={noop} onClose={noop} onDelete={onDelete} onRename={async () => {}}
  />));
  click('Select all');
  click('Delete selected');
  await act(async () => {
    [...container.querySelectorAll('button')].find((b) => b.textContent === 'Delete')!.click();
  });
  expect(container.querySelector('[role="alert"]')?.textContent).toContain('Wait for the current turn');
  expect(container.textContent).toContain('3 selected');
  expect(container.querySelectorAll('.conv-row')).toHaveLength(3);
  click('Delete selected');
  await act(async () => {
    [...container.querySelectorAll('button')].find((b) => b.textContent === 'Delete')!.click();
  });
  expect(onDelete).toHaveBeenNthCalledWith(2, ['one', 'two', 'three']);
  expect(container.textContent).toContain('0 selected');
});


test('an open transfer locks history actions without disabling the transfer dialog', () => {
  act(() => root.render(<SessionHistoryDialog
    sessions={sessions} title="Manage Chats" loading={false}
    onOpen={noop} onNew={noop} onClose={noop} onDelete={async () => {}} onRename={async () => {}}
    transferBusy extra={<button>Transfer action</button>}
  />));
  const button = (name: string) => [...container.querySelectorAll('button')].find((b) => b.textContent?.trim() === name)!;
  expect(button('Close').disabled).toBe(true);
  expect(button('+ Start New Chat').disabled).toBe(true);
  expect(button('Select all').disabled).toBe(true);
  expect(container.querySelector<HTMLInputElement>('input[type=checkbox]')?.disabled).toBe(true);
  expect(container.querySelector('fieldset')?.disabled).toBe(false);
  expect(button('Transfer action').disabled).toBe(false);
});
