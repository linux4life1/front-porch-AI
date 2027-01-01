import { describe, expect, it } from 'vitest';
import {
  applyTranscriptSpan, revealAroundSpan, revealLatestSpan,
  revealNewerSpan, shouldShowJumpToLatest,
} from './transcriptWindow';

describe('return to the actual latest message', () => {
  it('pages toward newer messages and restores only the cached tail of a long chat', () => {
    const span = { start: 0, end: 0 };
    applyTranscriptSpan(span, { previousLength: 0, nextLength: 10000, opened: true, prepended: false, nearTop: false });
    expect(span).toEqual({ start: 9976, end: 10000 });
    expect(shouldShowJumpToLatest(span, 10000, 0)).toBe(false);
    expect(revealAroundSpan(span, 0, 10000)).toBe(true);
    expect(span).toEqual({ start: 0, end: 12 });
    expect(shouldShowJumpToLatest(span, 10000, 0)).toBe(true);
    expect(revealNewerSpan(span, 10000)).toBe(true);
    expect(span).toEqual({ start: 0, end: 36 });
    revealLatestSpan(span, 10000);
    expect(span).toEqual({ start: 9976, end: 10000 });
    expect(shouldShowJumpToLatest(span, 10000, 0)).toBe(false);
    expect(shouldShowJumpToLatest(span, 10000, 300)).toBe(true);
  });

  it('preserves an expanded range on return and clamps a new page to the real tip', () => {
    const span = { start: 780, end: 990 };
    expect(revealNewerSpan(span, 1000)).toBe(true);
    expect(span).toEqual({ start: 780, end: 1000 });
    expect(revealNewerSpan(span, 1000)).toBe(false);
    revealLatestSpan(span, 1000);
    expect(span).toEqual({ start: 780, end: 1000 });
    expect(shouldShowJumpToLatest(span, 1000, 0)).toBe(false);
  });

  it('keeps absolute position on background prepends, never confuses rendered end with cached newest', () => {
    const span = {start: 0, end: 12};
    applyTranscriptSpan(span, { previousLength: 200, nextLength: 1200, opened: false, prepended: true, nearTop: false });
    expect(span).toEqual({start: 1000, end: 1012});
    expect(shouldShowJumpToLatest(span, 1200, 0)).toBe(true);
    revealLatestSpan(span, 1200);
    expect(span).toEqual({start: 1176, end: 1200});
    expect(shouldShowJumpToLatest(span, 1200, 0)).toBe(false);
  });
});
