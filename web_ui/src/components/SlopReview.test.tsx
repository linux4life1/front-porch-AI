// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act, createRef } from 'react';
import { createRoot } from 'react-dom/client';
import { ChatMessageList } from './ChatMessageList';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it } from 'vitest';
import type { StoryProject } from '../storyTypes';
import { MessageContent } from './MessageContent';
import { MarkedProse, replyCheckInput, storyCheckInput } from './SlopReview';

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
