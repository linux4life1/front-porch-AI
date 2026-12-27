// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { BubbleActions, MessageActions } from './MessageActions';
import { type Message } from './chatTypes';

(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

vi.mock('../utils/copyText', () => ({
  copyText: vi.fn(async (text: string) => text.length > 0),
}));

import { copyText } from '../utils/copyText';

let container: HTMLDivElement;
let root: Root;

beforeEach(() => {
  container = document.createElement('div');
  document.body.append(container);
  root = createRoot(container);
  vi.mocked(copyText).mockClear();
});

afterEach(() => {
  act(() => root.unmount());
  container.remove();
});

function msg(partial: Partial<Message> & Pick<Message, 'text' | 'isUser'>): Message {
  return {
    index: 1,
    sender: partial.isUser ? 'User' : 'Aria Vale',
    ...partial,
  };
}

function noop() {}

function renderPhone(m: Message, busy = false) {
  act(() => {
    root.render(
      <MessageActions
        m={m}
        isLast={false}
        busy={busy}
        canSpeak={false}
        onSwipe={noop}
        onRegenerate={noop}
        onContinue={noop}
        onFork={noop}
        onEdit={noop}
        onDelete={noop}
      />,
    );
  });
}

function renderWide(m: Message, busy = false) {
  act(() => {
    root.render(
      <BubbleActions
        m={m}
        isLast={false}
        busy={busy}
        canSpeak={false}
        onFork={noop}
        onEdit={noop}
        onDelete={noop}
      />,
    );
  });
}

function copyButton(): HTMLButtonElement | null {
  return container.querySelector('button[title="Copy message"], button[title="Copied"]');
}

test('phone and wide Copy put raw user and AI text on the clipboard', async () => {
  const raw = 'She said "stay" — *quietly*.';
  renderPhone(msg({ text: raw, isUser: true }));
  const phone = copyButton();
  expect(phone).not.toBeNull();
  expect(phone?.disabled).toBe(false);
  await act(async () => {
    phone!.click();
  });
  expect(copyText).toHaveBeenCalledWith(raw);
  expect(copyButton()?.title).toBe('Copied');

  renderWide(msg({ text: '"The lamp never goes dark."', isUser: false }));
  await act(async () => {
    copyButton()!.click();
  });
  expect(copyText).toHaveBeenCalledWith('"The lamp never goes dark."');
  expect(copyButton()?.getAttribute('aria-label')).toBe('Copied');

  renderWide(msg({
    text: 'Stay.',
    isUser: false,
    thinkingContent: 'keep the lamp lit',
  }));
  await act(async () => {
    copyButton()!.click();
  });
  expect(copyText).toHaveBeenCalledWith('<think>\nkeep the lamp lit\n</think>\nStay.');
});

test('Copy hides on empty text and stays enabled while a reply is generating', async () => {
  renderPhone(msg({ text: '   ', isUser: true }));
  expect(copyButton()).toBeNull();
  expect(container.querySelector('button[title="Edit"]')).not.toBeNull();

  renderWide(msg({ text: '', isUser: false, image: 'gen.png' }));
  expect(copyButton()).toBeNull();
  expect(container.querySelector('button[title="Delete"]')).not.toBeNull();

  const live = 'Still streaming *this* line.';
  renderPhone(msg({ text: live, isUser: false }), true);
  const phone = copyButton();
  expect(phone).not.toBeNull();
  expect(phone?.disabled).toBe(false);
  expect(container.querySelector('button[title="Edit"]')).toHaveProperty('disabled', true);
  await act(async () => {
    phone!.click();
  });
  expect(copyText).toHaveBeenCalledWith(live);

  renderWide(msg({ text: live, isUser: true }), true);
  expect(copyButton()?.disabled).toBe(false);
  expect(container.querySelector('button[title="Edit"]')).toHaveProperty('disabled', true);
});
