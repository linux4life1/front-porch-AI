// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act, createRef } from 'react';
import { createRoot } from 'react-dom/client';
import { ChatMessageList } from './ChatMessageList';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it, vi } from 'vitest';
import type { StoryProject } from '../storyTypes';
import { MessageContent } from './MessageContent';
import { ChatSlopReview, MarkedProse, replyCheckInput, storyCheckInput, type SlopException } from './SlopReview';
import { api } from '../api/client';

it('keeps review panels closed until a marked phrase is selected', () => {
  const host = document.createElement('div');
  const root = createRoot(host);
  const noop = () => {};
  const messages = [{ index: 0, text: 'Evening.', sender: 'Mara', isUser: false, checkProse: true }];
  const render = (streaming: string, enabled = false) => act(() => {
    root.render(<ChatMessageList messages={messages} castById={new Map()} multiCast={false}
      lastIndex={0} busy={!!streaming} canSpeak={false} onBeginEdit={noop}
      onSwipe={noop} onRegenerate={noop} onContinue={noop} onFork={noop} onDelete={noop}
      onReprocess={noop} onRevert={noop} streaming={streaming} genStatus={null}
      scrollRef={createRef<HTMLDivElement>()} sessionId="harbor"
      checkProse={enabled} />);
  });
  try {
    render('');
    expect(host.querySelector('.slop-chat')).toBeNull();
    expect(host.querySelector('.msg-row')?.textContent).toContain('Evening.');
    render('Still writing…', true);
    expect(host.querySelector('.slop-chat')).toBeNull();
    render('', true);
    expect(host.querySelector('.slop-chat')).toBeNull();
    expect(host.querySelector('.msg-row')?.textContent).toContain('Evening.');
    render('');
    expect(host.querySelector('.slop-chat')).toBeNull();
  } finally {
    act(() => root.unmount());
  }
});

it('underlines the exact second occurrence after emoji and mixed paragraph breaks', () => {
  const text = '🌊 Only time would tell.\r\n\r\nOnly time would tell.\n“No.”';
  const start = text.lastIndexOf('Only');
  const html = renderToStaticMarkup(<MarkedProse text={text}
    findings={[{ start, end: start + 4, label: 'Stock transition', advice: '', note: '' }]} />);
  const host = document.createElement('div');
  host.innerHTML = html;
  const paragraphs = host.querySelectorAll('p');
  expect(paragraphs).toHaveLength(2);
  expect(paragraphs[0].querySelector('.slop-mark')).toBeNull();
  expect(paragraphs[1].querySelector('.slop-mark')?.textContent).toBe('Only');
  expect(paragraphs[1].textContent).toBe('Only time would tell.\n“No.”');
});

it('sends only finished prior beats, newest first, with script and cast context', () => {
  const p = {
    scenes: { '0': [{}], '1': [{}] }, beats: { '0-0': [{}, {}], '1-0': [{}, {}, {}] },
    prose: { '0-0-0': { final: 'Across acts' }, '0-0-1': { draft: 'unfinished' },
      '1-0-0': { final: 'Previous' }, '1-0-1': { final: 'Current' }, '1-0-2': { final: 'Future' } },
    story_format: 'audioDrama', style: { genre: 'mystery' }, selected_genres: ['Gothic'], cast: [{ name: 'Mara' }],
  } as unknown as StoryProject;
  expect(storyCheckInput(p, 1, 0, 1, 'Current')).toEqual({
    history: ['Previous', 'Across acts'], names: ['Mara'], script: true, genre: 'mystery Gothic', text: 'Current',
  });
  expect(storyCheckInput(p, 0, 0, 0, 'Opening').history).toEqual([]);
  expect(storyCheckInput(p, 1, 0, 0, 'Previous').history).toEqual(['Across acts']);
});

it('only checks eligible replies and separates speakers even with matching names', () => {
  const first = { index: 0, sender: 'Mara', text: 'Previous', characterId: 'a', checkProse: true, isUser: false };
  const messages = [
    first, { ...first, index: 1, text: 'Other', characterId: 'b' },
    { ...first, index: 2, checkProse: false, text: 'Dream' },
    { ...first, index: 3, text: 'Current', thinkingContent: 'Hidden' },
  ];
  expect(replyCheckInput(messages, 3)).toEqual({ text: 'Current', history: ['Previous'], names: ['Mara'] });
  messages[0].text = 'Edited';
  expect(replyCheckInput(messages, 3).history).toEqual(['Edited']);
  messages.shift();
  expect(replyCheckInput(messages, 2).history).toEqual([]);
});

it('marks and selects the exact repeated phrase inside live roleplay styling', () => {
  const text = '🌊 “Only time would tell.” *Only time would tell.*';
  const start = text.lastIndexOf('Only');
  const f = { start, end: start + 20, label: 'Stock transition', advice: '', note: '' };
  const host = document.createElement('div');
  const root = createRoot(host);
  let selected = -1;
  try {
    act(() => root.render(<MessageContent text={text} findings={[f]} onFinding={hit => { selected = hit.start; }} />));
    expect(host.querySelectorAll('.slop-mark')).toHaveLength(1);
    const button = host.querySelector<HTMLElement>('.slop-mark[role="button"]')!;
    expect(button.textContent).toBe('Only time would tell');
    act(() => button.click());
    expect(selected).toBe(start);
    act(() => root.render(<MessageContent text="Updated" findings={[]} />));
    expect(host.querySelector('.slop-mark')).toBeNull();
  } finally {
    act(() => root.unmount());
  }
});


it('only sends intentional phrases for the matching speaker identity', () => {
  const messages = [
    { index: 0, text: 'Only time would tell.', sender: 'Mara', characterId: 'a', isUser: false, checkProse: true },
    { index: 1, text: 'Only time would tell.', sender: 'Mara', characterId: 'b', isUser: false, checkProse: true },
  ];
  const exceptions = [{ speakerKey: 'id:a', speaker: 'Mara', phrase: 'Only time would tell' }];
  expect(replyCheckInput(messages, 0, exceptions).accepted).toEqual(['Only time would tell']);
  expect(replyCheckInput(messages, 1, exceptions).accepted).toBeUndefined();
});

it('marks a finding intentional, rescans without it, and exposes reversible exceptions', async () => {
  vi.useFakeTimers();
  const host = document.createElement('div');
  const root = createRoot(host);
  const text = 'Only time would tell.';
  const reply = { index: 0, text, sender: 'Mara', characterId: 'a', isUser: false, checkProse: true, speechRef: 'chat/1/0/0' };
  const finding = { start: 0, end: 20, label: 'Stock transition', advice: 'Try another phrase.', note: '' };
  let exceptions: SlopException[] = [];
  const post = vi.spyOn(api, 'post').mockImplementation(async (route, body) => {
    const value = body as { accepted?: string[]; action?: string };
    if (route === '/api/stories/slop-check') return { findings: value.accepted?.length ? [] : [finding] } as never;
    if (route === '/api/chat/slop-exceptions') {
      exceptions = value.action === 'mark' ? [{ speakerKey: 'id:a', speaker: 'Mara', phrase: 'Only time would tell' }] : [];
      return { exceptions } as never;
    }
    throw new Error('Unexpected route ' + route);
  });
  const render = () => root.render(<ChatSlopReview reply={reply} sessionId="chat" exceptions={exceptions}
    input={replyCheckInput([reply], 0, exceptions)} onApplied={render} />);
  try {
    await act(async () => { render(); });
    await act(async () => { await vi.runOnlyPendingTimersAsync(); });
    expect(host.querySelector('.slop-mark')).not.toBeNull();
    await act(async () => { host.querySelector<HTMLElement>('.slop-mark')!.click(); });
    const button = [...host.querySelectorAll('button')].find(b => b.textContent === 'Mark as intentional')!;
    await act(async () => { button.click(); });
    await act(async () => { await vi.runOnlyPendingTimersAsync(); });
    expect(post).toHaveBeenCalledWith('/api/chat/slop-exceptions', {
      action: 'mark', sessionId: 'chat', ref: reply.speechRef, text, start: 0, end: 20,
    });
    expect(host.querySelector('.slop-mark')).toBeNull();
    expect(host.textContent).toContain('Intentional phrases (1)');
    const remove = [...host.querySelectorAll('button')].find(b => b.textContent === 'Remove exception')!;
    await act(async () => { remove.click(); });
    await act(async () => { await vi.runOnlyPendingTimersAsync(); });
    expect(post).toHaveBeenCalledWith('/api/chat/slop-exceptions', {
      action: 'remove', sessionId: 'chat', speakerKey: 'id:a', phrase: 'Only time would tell',
    });
    expect(host.querySelector('.slop-mark')).not.toBeNull();
    expect(host.textContent).not.toContain('Intentional phrases (1)');
  } finally {
    await act(async () => root.unmount());
    post.mockRestore();
    vi.useRealTimers();
  }
});
