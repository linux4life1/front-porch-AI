// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The scrolling chat transcript: per-message bubbles (with speaker labels in a
// multi-character scene, collapsible thinking blocks, Realism/Needs chips, and
// the per-message action toolbar) plus the live streaming bubble. Message edit
// is a fullscreen modal owned by ChatPage (MessageEditModal).

import { memo, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode, type RefObject } from 'react';
import { moodAtmosphereOf, type MoodLook, type MoodPaints } from '../theme/moodAtmosphere';import {
  classifyTranscriptGrowth,
  followTranscriptWhileStreaming,
  holdTranscriptAfterPrepend,
  isTranscriptPrepend,
  pinTranscriptToLatest,
  transcriptHeadKey,
  transcriptTipKey,
} from '../pages/chat/transcriptAutoScroll';
import { applyTranscriptSpan, revealOlderSpan, revealAroundSpan, revealNewerSpan, revealLatestSpan, shouldShowJumpToLatest, type TranscriptSpan } from '../pages/chat/transcriptWindow';
import { useFindSurface, markRanges } from './chatSearch';
import { ChatSlopReview, replyCheckInput, type CheckInput, type SlopException } from './SlopReview';
import { MessageContent } from './MessageContent';
import { ChipsRow } from './ChipsRow';
import { MessageActions, BubbleActions, ReplyActions } from './MessageActions';
import { type CastMember } from './CastBar';
import { type Message } from './chatTypes';
import { cardLookStyle, loadCardFonts } from './cardLook';
import { splitStreamingReasoning } from '../utils/reasoningMarkers';
import { DIRECTOR_CHARACTER_ID } from './DirectorStrip';
import { IconTrash } from './chatLineIcons';

export type GenStatus = {
  phase: string;
  elapsed?: number;
  busyWith: string | null;
  queued: number;
  promptCur: number | null;
  promptConfirmed?: number | null;
  promptTotal: number | null;
  promptDone: boolean;
  estFraction: number | null;
  secondsLeft?: number | null;
  genCur: number | null;
  genTotal: number | null;
};

function fmtExact(n: number): string {
  return n.toLocaleString('en-US');
}

function fmtLeft(seconds: number | null | undefined): string {
  if (seconds == null || !Number.isFinite(seconds)) return '';
  if (seconds < 60) return ` · ~${Math.min(60, Math.max(5, Math.ceil(seconds / 5) * 5))}s left`;
  return ` · ~${Math.ceil(seconds / 60)} min left`;
}

type GenStatusView = {
  label: string;
  /** The bar's lighter fill: the estimate (null = no bar). */
  fraction: number | null;
  /** The bar's solid fill: what the backend confirmed. */
  confirmed?: number;
};

function genStatusLabel(s: GenStatus): GenStatusView {
  if (s.phase === 'impersonating') return { label: 'Writing your reply…', fraction: null };
  const queueNote =
    s.queued > 0 ? ` — ${s.queued} request${s.queued === 1 ? '' : 's'} queued` : '';
  const hasLive = s.promptTotal != null && s.promptTotal > 0;
  const total = s.promptTotal ?? 0;
  const confirmedTokens = s.promptDone ? total : (s.promptConfirmed ?? 0);
  const confirmed = hasLive ? Math.min(1, confirmedTokens / total) : 0;
  const fraction = hasLive ? Math.max(confirmed, s.estFraction ?? confirmed) : null;
  const pct = Math.floor(confirmed * 100);
  const counts = hasLive ? `${fmtExact(confirmedTokens)} / ${fmtExact(total)} tokens` : '';
  if (s.busyWith) {
    const pass =
      s.busyWith === 'journal'
        ? 'journal pass'
        : s.busyWith === 'growth'
          ? 'growth pass'
          : s.busyWith;
    if (hasLive) {
      const stage =
        (s.genTotal ?? 0) > 0
          ? `writing (${s.genCur} tokens)`
          : s.promptDone
            ? 'finishing up'
            : `reading ${counts} (${pct}%)`;
      return { label: `Waiting — ${pass} is using the model: ${stage}`, fraction, confirmed };
    }
    return { label: `Waiting — ${pass} is using the model…`, fraction: null };
  }
  if (hasLive && !s.promptDone) {
    return {
      label: `Reading prompt — ${counts} (${pct}%)${fmtLeft(s.secondsLeft)}${queueNote}`,
      fraction,
      confirmed,
    };
  }
  if (hasLive) {
    return {
      label:
        (s.genTotal ?? 0) > 0
          ? `Starting the reply — ${s.genCur} tokens written${queueNote}`
          : `Prompt read — starting the reply…${queueNote}`,
      fraction: 1,
      confirmed: 1,
    };
  }
  if (s.phase === 'thinking') return { label: 'Model is thinking…', fraction: null };
  const secs =
    s.elapsed != null && s.elapsed >= 1 ? ` (${Math.floor(s.elapsed)}s)` : '';
  return { label: `Processing prompt…${secs}`, fraction: null };
}

type TranscriptProps = {
  review?: { reply: Message; input: CheckInput; onApplied?: () => void; sessionId?: string | null; exceptions?: SlopException[] };
  messages: Message[];
  castById: Map<string, CastMember>;
  multiCast: boolean;
  lastIndex: number;
  busy: boolean;
  /** The turn is still settling (post-gen, a Feelings re-score): no reprocess. */
  settling?: boolean;
  canSpeak: boolean;
  onBeginEdit: (m: Message) => void;
  onSwipe: (index: number, direction: number, critique?: string) => void;
  onRegenerate: (
    critique?: string,
    lookup?: { source: 'web' | 'wiki'; query: string },
    target?: 'mainCharacter',
  ) => void;
  /** The host reply buried under Scene Guest chimes; its bubble gets the
   *  second ⟳ (desktop `regenerableHostBelowGuestsIndex`). */
  regenerableHostBelowGuests?: number | null;
  lookupWeb?: boolean;
  lookupWiki?: boolean;
  onContinue: () => void;
  onFork: (index: number) => void;
  onDelete: (index: number) => void;
  onReprocess: (index: number) => void;
  onRevert: (index: number) => void;
  greetCount?: number;
  greetingIndex?: number;
  onVariantPicked?: () => void;
  onActionFailed?: (what: string, e: unknown) => void;
  /** Fired when a generated chat image finishes loading (late height). */
  onChatImageLoad?: () => void;
  /** Appearance → Mood on the character at its full level: the latest reply
   *  wears its mood. The colours are the desktop's (chat state `moodPaints`). */
  moodLook?: MoodLook;
  moodPaints?: MoodPaints | null;
  /** The 1:1 host's live mood, so a bubble whose stamp still matches it paints at full loudness. */
  liveMood?: { emotion: string; intensity: string; held: number } | null;
  /** The desktop window's row layout: avatar column, name + actions inside
   *  the bubble's top row, reply controls under the bubble. Every width
   *  renders it (PR 1a wide, PR 1b phone and tablet); the flat hover row
   *  below is the legacy path its unit tests still exercise. */
  isDesktop?: boolean;
};

const TranscriptRows = memo(function TranscriptRows({
  review,
  messages,
  castById,
  multiCast,
  lastIndex,
  busy,
  settling,
  canSpeak,
  onBeginEdit,
  onSwipe,
  onRegenerate,
  regenerableHostBelowGuests = null,
  lookupWeb,
  lookupWiki,
  onContinue,
  onFork,
  onDelete,
  onReprocess,
  onRevert,
  greetCount,
  greetingIndex,
  onVariantPicked,
  onActionFailed,
  onChatImageLoad,
  moodLook,
  moodPaints,
  liveMood,
  isDesktop,
}: TranscriptProps) {
  const moodTarget = moodLook?.level === 'all' && moodPaints
    ? [...messages].reverse().find((m) => !m.isUser && m.characterId !== DIRECTOR_CHARACTER_ID)
    : undefined;
  const moodOf = (m: Message): { className: string; style?: CSSProperties } => {
    if (m !== moodTarget || !moodPaints) return { className: '' };
    const label = m.chips?.emotionLabel ?? '';
    const speaker = m.characterId ? castById.get(m.characterId) : undefined;
    const liveMatches = liveMood && liveMood.emotion.trim().toLowerCase() === label.trim().toLowerCase();
    const castMatches = speaker?.emotion && speaker.emotion.trim().toLowerCase() === label.trim().toLowerCase();
    const mood = moodAtmosphereOf(
      label,
      liveMatches ? liveMood.intensity : castMatches ? 'moderate' : 'mild',
      liveMatches ? liveMood.held : 0,
      moodLook?.drama ?? 1,
    );
    if (!mood.tone || mood.strength <= 0) return { className: '' };
    return {
      className: ` mood-bubble tone-${mood.tone}`,
      style: { '--mood-hue': moodPaints.tones[mood.tone], '--mood-a': mood.strength.toFixed(3) } as CSSProperties,
    };
  };
  const bubbleStyle = (m: Message, isDirectorNote: boolean): CSSProperties | undefined => {
    const mood = moodOf(m).style;
    const look = cardLookStyle(m.look, isDirectorNote ? 'director' : m.isUser ? 'user' : 'ai');
    return mood || look ? { ...mood, ...look } : undefined;
  };
  const cardFonts = messages.flatMap((m) => (m.look?.font ? [m.look.font] : [])).join('\n');
  useEffect(() => {
    if (cardFonts) loadCardFonts(cardFonts.split('\n'));
  }, [cardFonts]);
  const userHasReplied = messages.some((m) => m.isUser);
  const find = useFindSurface();
  const markSpeaker = (m: Message, name: string): ReactNode => {
    const hits = find?.byMessage.get(m.index);
    if (!find || !hits?.sender.length || name !== m.sender) return name;
    const active = find.active;
    const activeStart =
      active && active.messageIndex === m.index && active.region === 'sender' ? active.start : null;
    return markRanges(name, 0, hits.sender, activeStart, `sf${m.index}`);
  };
  return (
    <>
      {messages.map((m) => {
        const speaker = !m.isUser && m.characterId ? castById.get(m.characterId) : undefined;
        const isDirectorNote = m.characterId === DIRECTOR_CHARACTER_ID;
        if (m.isDream) {
          return (
            <div key={m.rowKey ?? m.index} className="msg-row">
              <div className="dream-banner">
                🌙 <em>{m.sender} dreamt: {m.text}</em>
              </div>
            </div>
          );
        }
        const speakerName = speaker?.name ?? m.sender;
        if (isDesktop) {
          const rowClass = `msg-row msg-row-desktop${m.isUser && !isDirectorNote ? ' user-row' : ''}`;
          return (
            <div key={m.rowKey ?? m.index} data-msg-index={m.index} className={rowClass}>
              <div className="msg-avatar-col">
                <span className="msg-avatar" aria-hidden>
                  {speakerName.charAt(0).toUpperCase()}
                </span>
                <span className={m.isUser ? 'msg-number user' : 'msg-number'}>
                  #{(m.position ?? m.index) + 1}
                </span>
              </div>
              <div className="msg-main">
                <div
                  className={(isDirectorNote ? 'bubble director-note' : m.isUser ? 'bubble user' : 'bubble ai') + moodOf(m).className}
                  style={bubbleStyle(m, isDirectorNote)}
                  data-card-look={m.look && !isDirectorNote ? '' : undefined}
                >
                  <div className={`msg-actions bubble-actions${m.isUser ? ' user' : ''}`}>
                    <span className="msg-speaker">{markSpeaker(m, speakerName)}</span>
                    {m.isNarration ? (
                      <button
                        className="icon-btn"
                        title="Delete"
                        disabled={busy && m.index === lastIndex}
                        onClick={() => onDelete(m.index)}
                      >
                        <IconTrash />
                      </button>
                    ) : (
                      <BubbleActions
                        m={m}
                        isLast={m.index === lastIndex}
                        busy={busy}
                        canSpeak={canSpeak}
                        onFork={() => onFork(m.index)}
                        onEdit={() => onBeginEdit(m)}
                        onDelete={() => onDelete(m.index)}
                      />
                    )}
                  </div>
                  {isDirectorNote && (
                    <span className="director-note-label">{m.isNarration ? '📜 Narrator' : '🎬 Director'}</span>
                  )}
                  {m.hasThinking && m.thinkingContent && (
                    <details className="thinking">
                      <summary>💭 Thoughts</summary>
                      <div className="thinking-body">{m.thinkingContent}</div>
                    </details>
                  )}
                  {m.image && (
                    <img
                      className="chat-image"
                      src={`/api/image/saved/${encodeURIComponent(m.image)}`}
                      alt={m.imagePrompt || 'generated image'}
                      title={m.imagePrompt}
                      loading="lazy"
                      onLoad={onChatImageLoad}
                    />
                  )}
                  {m.text ? (
                    review?.reply === m
                  ? <ChatSlopReview key={m.speechRef ?? m.index} {...review} plainProse={m.botProse || m.scenarioProse} find={find} />
                  : <MessageContent text={m.text} plainProse={m.botProse || m.scenarioProse} find={find} msgIndex={m.index} />
                  ) : !m.isUser && m.thinkingContent && !(busy && m.index === lastIndex) ? (
                    <span className="muted small">
                      💭 Only thoughts this turn — Continue or Regenerate for a
                      spoken reply.
                    </span>
                  ) : null}
                  {!m.isUser && m.chips && (
                    <ChipsRow
                      chips={m.chips}
                      isLast={m.index === lastIndex}
                      busy={busy || !!settling}
                      onReprocess={() => onReprocess(m.index)}
                      onRevert={() => onRevert(m.index)}
                    />
                  )}
                  <div className={`msg-actions reply-actions${m.isUser ? ' user' : ''}`}>
                    {!m.isNarration && (
                      <ReplyActions
                        m={m}
                        isLast={m.index === lastIndex}
                        busy={busy}
                        greetCount={greetCount}
                        greetingIndex={greetingIndex}
                        userHasReplied={userHasReplied}
                        onSwipe={onSwipe}
                        onRegenerate={onRegenerate}
                        regenerableHostBelowGuests={regenerableHostBelowGuests}
                        lookupWeb={lookupWeb}
                        lookupWiki={lookupWiki}
                        onContinue={onContinue}
                        onVariantPicked={onVariantPicked}
                        onActionFailed={onActionFailed}
                      />
                    )}
                  </div>
                </div>
              </div>
            </div>
          );
        }
        return (
          <div key={m.rowKey ?? m.index} data-msg-index={m.index} className="msg-row">
            {multiCast && speaker && <span className="msg-speaker">{markSpeaker(m, speaker.name)}</span>}
            <span className={m.isUser ? 'msg-number user' : 'msg-number'}>
              #{(m.position ?? m.index) + 1}
            </span>
            {m.hasThinking && m.thinkingContent && (
              <details className="thinking">
                <summary>💭 Thoughts</summary>
                <div className="thinking-body">{m.thinkingContent}</div>
              </details>
            )}
            <div
              className={(isDirectorNote ? 'bubble director-note' : m.isUser ? 'bubble user' : 'bubble ai') + moodOf(m).className}
              style={bubbleStyle(m, isDirectorNote)}
              data-card-look={m.look && !isDirectorNote ? '' : undefined}
            >
              {isDirectorNote && (
                <span className="director-note-label">{m.isNarration ? '📜 Narrator' : '🎬 Director'}</span>
              )}
              {m.image && (
                <img
                  className="chat-image"
                  src={`/api/image/saved/${encodeURIComponent(m.image)}`}
                  alt={m.imagePrompt || 'generated image'}
                  title={m.imagePrompt}
                  loading="lazy"
                  onLoad={onChatImageLoad}
                />
              )}
              {m.text ? (
                review?.reply === m
                  ? <ChatSlopReview key={m.speechRef ?? m.index} {...review} plainProse={m.botProse || m.scenarioProse} find={find} />
                  : <MessageContent text={m.text} plainProse={m.botProse || m.scenarioProse} find={find} msgIndex={m.index} />
              ) : !m.isUser && m.thinkingContent && !(busy && m.index === lastIndex) ? (
                <span className="muted small">
                  💭 Only thoughts this turn — Continue or Regenerate for a
                  spoken reply.
                </span>
              ) : null}
            </div>
            {!m.isUser && m.chips && (
              <ChipsRow
                chips={m.chips}
                isLast={m.index === lastIndex}
                busy={busy || !!settling}
                onReprocess={() => onReprocess(m.index)}
                onRevert={() => onRevert(m.index)}
              />
            )}
            {m.isNarration ? (
              <div className="msg-actions user">
                <button
                  className="icon-btn"
                  title="Delete"
                  disabled={busy && m.index === lastIndex}
                  onClick={() => onDelete(m.index)}
                >
                  🗑
                </button>
              </div>
            ) : (
              <MessageActions
                m={m}
                isLast={m.index === lastIndex}
                busy={busy}
                canSpeak={canSpeak}
                greetCount={greetCount}
                greetingIndex={greetingIndex}
                userHasReplied={userHasReplied}
                onSwipe={onSwipe}
                onRegenerate={onRegenerate}
                regenerableHostBelowGuests={regenerableHostBelowGuests}
                lookupWeb={lookupWeb}
                lookupWiki={lookupWiki}
                onContinue={onContinue}
                onFork={() => onFork(m.index)}
                onEdit={() => onBeginEdit(m)}
                onDelete={() => onDelete(m.index)}
                onVariantPicked={onVariantPicked}
                onActionFailed={onActionFailed}
              />
            )}
          </div>
        );
      })}
    </>
  );
});

export function ChatMessageList({
  sessionId,
  streaming,
  streamingScenarioProse = false,
  genStatus,
  scrollRef,
  onScroll,
  followStreamingReplies = true,
  revealTarget,
  checkProse, speakerId, speakerName,
  onPhraseApplied, slopExceptions = [],
  ...transcript
}: TranscriptProps & {
  sessionId?: string | null;
  checkProse?: boolean;
  slopExceptions?: SlopException[];
  speakerId?: string | null;
  speakerName?: string;
  onPhraseApplied?: () => void;
  streaming: string;
  streamingScenarioProse?: boolean;
  genStatus: GenStatus | null;
  scrollRef: RefObject<HTMLDivElement>;
  onScroll?: () => void;
  followStreamingReplies?: boolean;
  /** ⌘F navigation: grow the mounted span around this row, then scroll
   * it to center. New object identity per navigation retriggers the seek. */
  revealTarget?: { index: number; tick: number } | null;
}) {
  const pinnedOpen = useRef<string | null>(null);
  const revealedTick = useRef<number | null>(null);
  const stickToLatest = useRef(false);
  const selfScroll = useRef(false);
  const contentRef = useRef<HTMLDivElement>(null);
  const prevTip = useRef('');
  const prevHead = useRef<string | undefined>(undefined);
  const prevLen = useRef(0);
  const prevHeight = useRef(0);
  const spanRef = useRef<TranscriptSpan>({ start: 0, end: 0 });
  const trackedFull = useRef(0);
  const spanSession = useRef<string | null | undefined>(undefined);
  const spanTip = useRef('');
  const spanHead = useRef<string | undefined>(undefined);
  const nearTop = useRef(false);
  const wasNearTop = useRef(false);
  const settled = useRef(false);
  const readerIntent = useRef(false);
  const latestRequested = useRef(false);
  const [showLatest, setShowLatest] = useState(false);
  const [spanRevision, bump] = useState(0);
  const full = transcript.messages;
  const fullTip = transcriptTipKey(full);
  const fullHead = transcriptHeadKey(full);
  const opened = spanSession.current !== sessionId || trackedFull.current === 0;
  const prepended =
    !opened &&
    isTranscriptPrepend({
      prevLen: trackedFull.current,
      prevTip: spanTip.current,
      nextLen: full.length,
      nextTip: fullTip,
      prevHead: spanHead.current,
      nextHead: fullHead,
    });
  applyTranscriptSpan(spanRef.current, {
    previousLength: trackedFull.current,
    nextLength: full.length,
    opened,
    prepended,
    nearTop: settled.current && nearTop.current,
  });
  if (revealTarget && full.length > 0 && !opened && revealedTick.current !== revealTarget.tick) {
    revealedTick.current = revealTarget.tick;
    stickToLatest.current = false;
    readerIntent.current = false;
    latestRequested.current = false;
    revealAroundSpan(
      spanRef.current,
      Math.min(revealTarget.index, full.length - 1),
      full.length,
    );
  }
  useLayoutEffect(() => {
    if (!revealTarget) return;
    const el =
      scrollRef.current?.querySelector('mark.find-hit.active') ??
      scrollRef.current?.querySelector(
        `[data-msg-index="${revealTarget.index}"]`,
      );
    el?.scrollIntoView({ behavior: 'smooth', block: 'center' });
  }, [revealTarget, scrollRef]);
  if (opened) {
    settled.current = false;
    readerIntent.current = false;
    latestRequested.current = false;
    nearTop.current = false;
    wasNearTop.current = false;
  }
  trackedFull.current = full.length;
  spanTip.current = fullTip;
  spanHead.current = fullHead;
  spanSession.current = sessionId ?? null;
  const { start: spanStart, end: spanEnd } = spanRef.current;
  if (spanEnd < full.length) stickToLatest.current = false;
  const visible = useMemo(() => full.slice(spanStart, spanEnd), [full, spanStart, spanEnd]);
  const pinSelf = useCallback((el: HTMLDivElement) => {
    selfScroll.current = true;
    try {
      pinTranscriptToLatest(el);
    } finally {
      selfScroll.current = false;
    }
  }, []);
  const syncLatestButton = useCallback(() => {
    const el = scrollRef.current;
    const extentAfter = el ? Math.max(0, el.scrollHeight - el.clientHeight - el.scrollTop) : 0;
    setShowLatest(shouldShowJumpToLatest(spanRef.current, trackedFull.current, extentAfter));
  }, [scrollRef]);
  const jumpToLatest = () => {
    readerIntent.current = false;
    latestRequested.current = true;
    nearTop.current = false;
    wasNearTop.current = false;
    revealLatestSpan(spanRef.current, trackedFull.current);
    bump(n => n + 1);
  };
  const repinIfStuck = useCallback(() => {
    const el = scrollRef.current;
    if (!el || !stickToLatest.current) return;
    if (streaming && !followStreamingReplies) {
      stickToLatest.current = false;
      return;
    }
    const max = Math.max(0, el.scrollHeight - el.clientHeight);
    if (el.scrollTop < max - 1) pinSelf(el);
  }, [followStreamingReplies, pinSelf, scrollRef, streaming]);
  useLayoutEffect(() => {
    const el = scrollRef.current;
    const nextTip = transcriptTipKey(visible);
    const nextHead = transcriptHeadKey(visible);
    const kind = classifyTranscriptGrowth({
      sessionId,
      prevSession: pinnedOpen.current,
      prevLen: prevLen.current,
      prevTip: prevTip.current,
      nextLen: visible.length,
      nextTip,
      prevHead: prevHead.current,
      nextHead,
    });
    if (latestRequested.current && el) {
      latestRequested.current = false;
      stickToLatest.current = true;
      pinSelf(el);
    } else if (kind === 'open' && el) {
      stickToLatest.current = true;
      pinSelf(el);
      pinnedOpen.current = sessionId ?? null;
    } else if (kind === 'prepend' && el) {
      stickToLatest.current = false;
      selfScroll.current = true;
      try {
        holdTranscriptAfterPrepend(el, prevHeight.current);
      } finally {
        selfScroll.current = false;
      }
    } else if (el) {
      selfScroll.current = true;
      try {
        followTranscriptWhileStreaming(el, {
          followEnabled: followStreamingReplies && spanRef.current.end >= trackedFull.current,
          generating: !!streaming,
          previousHeight: prevHeight.current,
        });
      } finally {
        selfScroll.current = false;
      }
    }
    prevLen.current = visible.length;
    prevTip.current = nextTip;
    prevHead.current = nextHead;
    prevHeight.current = el?.scrollHeight ?? 0;
    settled.current = true;
    syncLatestButton();
  }, [sessionId, visible, scrollRef, streaming, followStreamingReplies, pinSelf, syncLatestButton, spanRevision]);
  useLayoutEffect(() => {
    if (streaming && !followStreamingReplies) stickToLatest.current = false;
  }, [streaming, followStreamingReplies]);
  const repinRef = useRef(repinIfStuck);
  repinRef.current = repinIfStuck;
  const onChatImageLoad = useCallback(() => { repinRef.current(); syncLatestButton(); }, [syncLatestButton]);
  const [genStatusEl, setGenStatusEl] = useState<HTMLDivElement | null>(null);
  useLayoutEffect(() => {
    const content = contentRef.current;
    if (!content || typeof ResizeObserver === 'undefined') return;
    const obs = new ResizeObserver(() => {
      repinIfStuck();
      syncLatestButton();
    });
    obs.observe(content);
    if (scrollRef.current) obs.observe(scrollRef.current);
    if (genStatusEl) obs.observe(genStatusEl);
    return () => obs.disconnect();
  }, [repinIfStuck, genStatusEl, scrollRef, syncLatestButton]);
  const handleScroll = () => {
    const el = scrollRef.current;
    if (!el || !settled.current) return;
    syncLatestButton();
    if (!selfScroll.current && stickToLatest.current) {
      const max = Math.max(0, el.scrollHeight - el.clientHeight);
      if (el.scrollTop < max - 1) stickToLatest.current = false;
    }
    const atTop = el.scrollTop <= 64;
    const enteredTop = atTop && !wasNearTop.current;
    nearTop.current = atTop;
    wasNearTop.current = atTop;
    const atNewerEdge = el.scrollHeight - el.clientHeight - el.scrollTop <= 64;
    if (!atTop && atNewerEdge && readerIntent.current && revealNewerSpan(spanRef.current, trackedFull.current)) {
      readerIntent.current = false;
      bump(n => n + 1);
      return;
    }
    if (!enteredTop) return;
    prevHeight.current = el.scrollHeight;
    if (revealOlderSpan(spanRef.current, trackedFull.current)) {
      bump((n) => n + 1);
      return;
    }
    onScroll?.();
  };
  const readerTookOver = () => {
    readerIntent.current = true;
    stickToLatest.current = false;
  };
  let latest = full.length - 1;
  if (checkProse) while (latest >= 0 && !full[latest].checkProse) latest--;
  const review = checkProse && !streaming && !transcript.busy && !genStatus && latest >= 0
    ? { reply: full[latest], input: replyCheckInput(full, latest, slopExceptions), onApplied: onPhraseApplied, sessionId, exceptions: slopExceptions }
    : undefined;
  return (<>
    <div
      className="chat-messages"
      ref={scrollRef}
      onScroll={handleScroll}
      onPointerDown={readerTookOver}
      onWheel={readerTookOver}
      onTouchStart={readerTookOver}
      onKeyDown={event => { if (['ArrowDown', 'ArrowUp', 'PageDown', 'PageUp', 'End', 'Home'].includes(event.key)) readerTookOver(); }}
    >
      <div ref={contentRef}>
        <TranscriptRows
          {...transcript}
          messages={visible}
          review={review}
          onChatImageLoad={onChatImageLoad}
        />
      </div>
      {streaming && (() => {
        const { prose, thinking } = splitStreamingReasoning(streaming);
        return (
          <div className="bubble ai streaming">
            {thinking.trim() && (
              <LiveThinkBody text={thinking} followLatest={followStreamingReplies} />
            )}
            {prose && (checkProse
              ? <ChatSlopReview key={sessionId} plainProse={streamingScenarioProse}
                  input={replyCheckInput([...full, { index: full.length, sender: speakerName ?? '', characterId: speakerId ?? undefined, isUser: false, text: prose }], full.length, slopExceptions)} />
              : <MessageContent text={prose} plainProse={streamingScenarioProse} />)}
          </div>
        );
      })()}
      {!streaming && genStatus && (() => {
        const { label, fraction, confirmed } = genStatusLabel(genStatus);
        return (
          <div ref={setGenStatusEl} className="bubble ai streaming gen-status" aria-live="polite">
            <span className="muted small">{label}</span>
            {fraction != null && (
              <div className="gen-status-track">
                <div
                  className="gen-status-fill estimate"
                  style={{ width: `${Math.round(fraction * 100)}%` }}
                />
                <div
                  className="gen-status-fill"
                  style={{ width: `${Math.floor((confirmed ?? fraction) * 100)}%` }}
                />
              </div>
            )}
          </div>
        );
      })()}
    </div>
    {showLatest && <button className="jump-to-latest" type="button" onClick={jumpToLatest}>
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M12 4v15m-6-6 6 6 6-6" /></svg>
      Jump to latest
    </button>}
  </>);
}

function LiveThinkBody({
  text,
  followLatest,
}: {
  text: string;
  followLatest: boolean;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const prevHeight = useRef(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    followTranscriptWhileStreaming(el, {
      followEnabled: followLatest,
      generating: true,
      previousHeight: prevHeight.current,
      slop: 24,
    });
    prevHeight.current = el.scrollHeight;
  }, [text, followLatest]);
  return (
    <details className="thinking" open>
      <summary>💭 thinking…</summary>
      <div className="thinking-body" ref={ref}>{text}</div>
    </details>
  );
}
