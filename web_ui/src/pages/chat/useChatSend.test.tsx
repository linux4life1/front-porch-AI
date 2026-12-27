// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { useChatSend } from './useChatSend';
import { ApiError, api } from '../../api/client';
import type { Message } from '../../components/chatTypes';

vi.mock('../../api/client', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../../api/client')>();
  return {
    ...actual,
    api: {
      ...actual.api,
      post: vi.fn(),
    },
  };
});

const sampleMessage: Message = {
  index: 2,
  isUser: false,
  text: 'Original line',
  sender: 'Guide',
};

let container: HTMLDivElement;
let root: Root;

beforeEach(() => {
  vi.clearAllMocks();
  container = document.createElement('div');
  document.body.append(container);
  root = createRoot(container);
});

afterEach(() => {
  act(() => root.unmount());
  container.remove();
});

function button(label: string): HTMLButtonElement {
  const found = Array.from(container.querySelectorAll('button')).find((b) => b.textContent === label);
  if (!found) throw new Error(`Missing button "${label}"`);
  return found;
}

function textOf(testId: string): string {
  const el = container.querySelector(`[data-testid="${testId}"]`);
  if (!el) throw new Error(`Missing [data-testid="${testId}"]`);
  return el.textContent ?? '';
}

describe('useChatSend session binding', () => {
  function Harness({ sessionId, refresh }: { sessionId: string | null; refresh: () => Promise<void> }) {
    const send = useChatSend(refresh, sessionId);
    return (
      <div>
        <span data-testid="confirm">{send.pendingConfirm ? `${send.pendingConfirm.kind}:${send.pendingConfirm.index}` : 'none'}</span>
        <span data-testid="edit">{send.editTarget ? `${send.editTarget.index}:${send.editTarget.text}` : 'none'}</span>
        <span data-testid="reprocess">{send.reprocessIndex === null ? 'none' : String(send.reprocessIndex)}</span>
        <span data-testid="error">{send.actionError ?? 'none'}</span>
        <button onClick={() => send.del(2)}>open-delete</button>
        <button onClick={() => send.fork(2)}>open-fork</button>
        <button onClick={() => send.beginEdit(sampleMessage)}>open-edit</button>
        <button onClick={() => send.setReprocessIndex(2)}>open-reprocess</button>
        <button onClick={() => void send.confirmPending()}>confirm</button>
        <button onClick={() => void send.saveEdit('Edited line').catch(() => {})}>save-edit</button>
        <button onClick={() => void send.submitReprocess('try again', []).catch(() => {})}>submit-reprocess</button>
        <button onClick={() => void send.submitReprocessFeelings().catch(() => {})}>submit-feelings</button>
      </div>
    );
  }

  it('clears pending delete, edit, fork, and reprocess state when sessionId changes or hides', () => {
    const refresh = vi.fn().mockResolvedValue(undefined);
    act(() => root.render(<Harness sessionId="s1" refresh={refresh} />));

    act(() => {
      button('open-delete').click();
      button('open-edit').click();
      button('open-reprocess').click();
    });
    expect(textOf('confirm')).toBe('delete:2');
    expect(textOf('edit')).toBe('2:Original line');
    expect(textOf('reprocess')).toBe('2');

    // Remote switch hides old state (sessionId becomes null) then loads s2.
    act(() => root.render(<Harness sessionId={null} refresh={refresh} />));
    expect(textOf('confirm')).toBe('none');
    expect(textOf('edit')).toBe('none');
    expect(textOf('reprocess')).toBe('none');

    act(() => root.render(<Harness sessionId="s2" refresh={refresh} />));
    expect(textOf('confirm')).toBe('none');
    expect(textOf('edit')).toBe('none');
    expect(textOf('reprocess')).toBe('none');
  });

  it('sends captured sessionId on delete, fork, and edit and handles stale_session 409 conflicts', async () => {
    const refresh = vi.fn().mockResolvedValue(undefined);
    const post = vi.mocked(api.post);
    post.mockResolvedValue({});

    act(() => root.render(<Harness sessionId="s1" refresh={refresh} />));

    act(() => button('open-delete').click());
    await act(async () => {
      button('confirm').click();
    });
    expect(post).toHaveBeenCalledWith('/api/chat/delete', { index: 2, sessionId: 's1' });

    act(() => button('open-fork').click());
    await act(async () => {
      button('confirm').click();
    });
    expect(post).toHaveBeenCalledWith('/api/chat/fork', { index: 2, sessionId: 's1' });

    post.mockRejectedValueOnce(
      new ApiError(409, 'Chat switched to another conversation.', { code: 'stale_session' }),
    );
    act(() => button('open-edit').click());
    await act(async () => {
      button('save-edit').click();
    });
    expect(post).toHaveBeenCalledWith('/api/chat/edit', { index: 2, text: 'Edited line', sessionId: 's1' });
    expect(textOf('edit')).toBe('none');
    expect(textOf('error')).toContain('Chat switched to another conversation.');
    expect(refresh).toHaveBeenCalled();
  });

  it('keeps ReprocessNeedsModal open on non-stale 409s and closes it on stale_session 409s', async () => {
    const refresh = vi.fn().mockResolvedValue(undefined);
    const post = vi.mocked(api.post);

    act(() => root.render(<Harness sessionId="s1" refresh={refresh} />));
    act(() => button('open-reprocess').click());
    expect(textOf('reprocess')).toBe('2');

    // Domain 409 (e.g. unreadable feelings rescore) must leave modal open for inline retry.
    post.mockRejectedValueOnce(new ApiError(409, "The model's answer couldn't be read.", {}));
    await act(async () => {
      button('submit-feelings').click();
    });
    expect(post).toHaveBeenCalledWith('/api/chat/reprocess-feelings', { index: 2, sessionId: 's1' });
    expect(textOf('reprocess')).toBe('2');
    expect(refresh).not.toHaveBeenCalled();

    // Stale-session 409 must close the modal, report actionError, and refresh.
    post.mockRejectedValueOnce(
      new ApiError(409, 'Chat switched to another conversation.', { code: 'stale_session' }),
    );
    await act(async () => {
      button('submit-reprocess').click();
    });
    expect(post).toHaveBeenCalledWith('/api/chat/reprocess-needs', {
      index: 2,
      critique: 'try again',
      sessionId: 's1',
    });
    expect(textOf('reprocess')).toBe('none');
    expect(textOf('error')).toContain('Chat switched to another conversation.');
    expect(refresh).toHaveBeenCalledTimes(1);
  });
});

it('does not offer a late failed send from the previous conversation for retry', async () => {
  let send!: ReturnType<typeof useChatSend>;
  function Page({ id }: { id: string | null }) {
    send = useChatSend(async () => {}, id);
    return null;
  }
  let reject!: (error: Error) => void;
  const post = vi.mocked(api.post);
  post.mockImplementationOnce(() => new Promise((_, fail) => { reject = fail; }));
  act(() => root.render(<Page id="A" />));
  let pending!: Promise<void>;
  act(() => { pending = send.sendMessage('Only for A'); });
  act(() => root.render(<Page id={null} />));
  act(() => root.render(<Page id="B" />));
  await act(async () => {
    reject(new ApiError(409, 'session switched', { code: 'stale_session' }));
    await pending;
  });
  await act(async () => { await send.retrySend(); });
  expect(post).toHaveBeenCalledTimes(1);
  expect(send.sendError).toBeNull();
});
