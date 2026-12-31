// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act, createRef } from 'react';
import { createRoot } from 'react-dom/client';
import { ChatMessageList } from './ChatMessageList';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it } from 'vitest';
import type { StoryProject } from '../storyTypes';
import { ChatSlopReview, MarkedProse, replyCheckInput, storyCheckInput } from './SlopReview';

it('shows one opt-in check at the end of the active transcript only after generation', () => {
  const host = document.createElement('div');
  const root = createRoot(host);
  const noop = () => {};
  const messages = [{ index: 0, text: 'Evening.', sender: 'Mara', isUser: false, checkProse: true }];
  const render = (streaming: string) => act(() => {
    root.render(<ChatMessageList messages={messages} castById={new Map()} multiCast={false}
      lastIndex={0} busy={!!streaming} canSpeak={false} onBeginEdit={noop}
      onSwipe={noop} onRegenerate={noop} onContinue={noop} onFork={noop} onDelete={noop}
      onReprocess={noop} onRevert={noop} streaming={streaming} genStatus={null}
      scrollRef={createRef<HTMLDivElement>()} sessionId="harbor" />);
  });
  try {
    render('Still writing…');
    expect(host.querySelector('.slop-chat')).toBeNull();
    render('');
    expect(host.querySelectorAll('.chat-messages .slop-chat button')).toHaveLength(1);
    expect(host.querySelector('.slop-chat button')?.getAttribute('aria-expanded')).toBe('false');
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

it('keeps the chat check closed until requested and separates speakers even with matching names', () => {
  const first = { index: 0, sender: 'Mara', text: 'Previous', characterId: 'a', checkProse: true, isUser: false };
  const messages = [
    first, { ...first, index: 1, text: 'Other', characterId: 'b' },
    { ...first, index: 2, checkProse: false, text: 'Dream' },
    { ...first, index: 3, text: 'Current', thinkingContent: 'Hidden' },
  ];
  const render = (hidden: boolean) => renderToStaticMarkup(<ChatSlopReview messages={messages} hidden={hidden} />);
  expect(render(true)).toBe('');
  expect(render(false)).toContain('aria-expanded="false"');
  expect(replyCheckInput(messages, 3)).toEqual({ text: 'Current', history: ['Previous'], names: ['Mara'] });
  messages[0].text = 'Edited';
  expect(replyCheckInput(messages, 3).history).toEqual(['Edited']);
  messages.shift();
  expect(replyCheckInput(messages, 2).history).toEqual([]);
});
