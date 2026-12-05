// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useEffect, useMemo, useState, type MouseEvent as ReactMouseEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { CastBar } from '../components/CastBar';
import { DirectorStrip, ExitUndoBar } from '../components/DirectorStrip';
import { ChatMessageList } from '../components/ChatMessageList';
import { ChatComposer } from '../components/ChatComposer';
import { composerDraftOwnerKey, composerDraftSessionKey } from '../composerDraft';
import { ChatSidebar } from '../components/ChatSidebar';
import { ConversationsDrawer } from '../components/ConversationsDrawer';
import { ContextBudgetModal } from '../components/ContextBudgetModal';
import { StoryToolsModal } from './chat/StoryToolsModal';
import { ChatThemeSettings } from '../components/ChatThemeSettings';
import { PromptSourcePickerModal, PromptSourceSettings } from '../components/PromptSource';
import { ChatGenerationSection } from '../components/genPresets/ChatGenerationSection';
import { GenPresetChatToast } from '../components/genPresets/GenPresetChatToast';
import { ProcessingOverlay } from '../components/ProcessingOverlay';
import { useEvaluationView } from '../components/useEvaluationView';
import { type Realism } from '../components/chatTypes';
import { useLayout } from '../hooks/useBreakpoint';
import { ChatHeader } from './chat/ChatHeader';
import { ChatSidebarDrawer } from './chat/ChatSidebarDrawer';
import { ChatModelSwitcher } from './chat/ChatModelSwitcher';
import { useGroupTurnOrder, turnOrderLabel } from './chat/useGroupTurnOrder';
import { ChatNotices } from './chat/ChatNotices';
import { ChatOverlays } from './chat/ChatOverlays';
import { SceneEffectsCanvas } from './chat/SceneEffectsCanvas';
import { SceneBackdrop, parseSceneBackdrop } from './chat/SceneBackdrop';
import { SceneSkyCanvas, useSceneSky } from './chat/SceneSkyCanvas';
import { moodLookOf, moodPaintsOf } from '../theme/moodAtmosphere';
import { usePaintedThemeMode } from '../theme/usePaintedThemeMode';
import { useChatFind } from './chat/useChatFind';
import { useChatSend } from './chat/useChatSend';
import { useChatSession } from './chat/useChatSession';
import { useSceneSound } from './chat/useSceneSound';
import { FindBar } from '../components/FindBar';
import { FindSurfaceContext } from '../components/chatSearch';
import { useFollowStreamingReplies } from '../followStreaming';
import { useUserMessageSide } from '../userMessageSide';

export function ChatPage() {
  const navigate = useNavigate();
  // The sidebar is the desktop column at ≥1024 and the same card tree in a
  // drawer below that (PR 1b). Mount whichever one is on screen; a hidden
  // mount would still run every sidebar fetch (tools / journal / growth /
  // places).
  const { isDesktop, isPhone } = useLayout();
  const followStreamingReplies = useFollowStreamingReplies();
  const evaluationView = useEvaluationView();
  useUserMessageSide();
  const session = useChatSession();
  const send = useChatSend(session.refresh);
  const {
    opening, switching, state, loadError, streaming, streamingScenarioProse, chance, imageProg, genStatus,
    processing, showSessions, setShowSessions, sessions, loadingSessions,
    toolsBump, voice, impersonateFill, scrollRef, onTranscriptScroll, refresh, stop, revealFate,
    acceptFate, cancelRealism, dismissStoppedReply, skipObjectiveCheck, openSessions, loadSession, newChat,
  } = session;
  const {
    sendError, setSendError, actionError, setActionError, reportActionFailure,
    editTarget, setEditTarget, reprocessIndex, setReprocessIndex, sendMessage, retrySend, regenerate, continueGen, fork,
    swipe, del, pendingConfirm, confirmPending, cancelPending, beginEdit, saveEdit, saveAuthorNote, saveTheme,
    submitReprocess, submitReprocessFeelings, revertNeeds,
  } = send;
  // The Ambient Stage's sound: the scene's loop, thunder on the canvas's flashes.
  const sceneSound = useSceneSound(state?.scene);
  // Generating covers the settling post-gen passes and the stream, so the
  // stage's pause rule sees the whole reply.
  const sceneGenerating = !!state?.isGenerating || !!state?.isSettlingTurn || streaming !== '';
  // The story-clock sky: one player for the two canvases in the view below.
  const sky = useSceneSky(state?.scene, sceneGenerating);

  // Living Time §2: sessions whose welcome-back banner was dismissed (ephemeral).
  const [absenceDismissed, setAbsenceDismissed] = useState<Set<string>>(new Set());
  // ⌘F find-in-chat: server-scan counts + leaf highlight surface (parity
  // with the desktop ChatFindController).
  const lastTranscriptMsg = state?.messages?.[state.messages.length - 1];
  // Messages whose speaker label (multi-cast only) shows exactly the name
  // the engine scanned; sender hits anywhere else have nothing to light.
  const senderLabelShown = useMemo(() => {
    const cast = state?.cast ?? [];
    const shown = new Set<number>();
    if (cast.length < 2) return shown;
    const names = new Map(cast.map((c) => [c.id, c.name]));
    for (const m of state?.messages ?? []) {
      if (!m.isUser && m.characterId && names.get(m.characterId) === m.sender) shown.add(m.index);
    }
    return shown;
  }, [state?.cast, state?.messages]);
  const find = useChatFind({
    sessionId: state?.sessionId,
    senderLabelShown,
    transcriptVersion: `${state?.messages?.length ?? 0}|${lastTranscriptMsg?.text?.length ?? 0}`,
  });
  // Composer draft mirror — powers the lorebook "would trigger next" preview.
  const [draft, setDraft] = useState('');
  // Draft persistence box (composerDraft.ts): a never-sent chat (no user
  // line yet — the greeting is her voice) keys by owner so the next new
  // chat offers the line back; once a message has been sent the draft
  // rides the session, matching where the desktop stores it on its row.
  const composerHasUserLine = useMemo(
    () => (state?.messages ?? []).some((m) => m.isUser),
    [state?.messages],
  );
  const draftBox = useMemo(() => {
    const owner = state?.groupId ? `group_${state.groupId}` : state?.character?.id;
    if (!owner) return null;
    return {
      sessionKey: composerDraftSessionKey(state?.sessionId ?? owner),
      ownerKey: composerDraftOwnerKey(owner),
      fresh: !composerHasUserLine,
    };
  }, [state?.sessionId, state?.groupId, state?.character?.id, composerHasUserLine]);
  // Resizable insight sidebar (desktop) — width persists across sessions.
  const [asideWidth, setAsideWidth] = useState<number>(() => {
    const v = typeof localStorage !== 'undefined' ? localStorage.getItem('fpai.asideWidth') : null;
    const n = v ? parseInt(v, 10) : NaN;
    return Number.isFinite(n) ? Math.min(560, Math.max(260, n)) : 320;
  });
  // Desktop sidebar shown (header toggle). The choice persists like the
  // width does. Below 1024 the same button opens the drawer instead.
  const [showAside, setShowAside] = useState<boolean>(
    () => typeof localStorage === 'undefined' || localStorage.getItem('fpai.asideHidden') !== '1',
  );
  const toggleAside = () => {
    setShowAside((v) => {
      try { localStorage.setItem('fpai.asideHidden', v ? '1' : '0'); } catch { /* ignore */ }
      return !v;
    });
  };
  const toggleSidebar = () => {
    if (isDesktop) toggleAside();
    else setShowSidebar((v) => !v);
  };
  // Second header line for groups: the turn order comes from the tools
  // snapshot (the chat state does not carry it). Every width shows it.
  const groupTurnOrder = useGroupTurnOrder(
    state?.isGroupMode ?? false,
    toolsBump,
  );
  const leaveChat = () => {
    const idx = (window.history.state as { idx?: number } | null)?.idx ?? 0;
    if (idx > 0) navigate(-1);
    else navigate('/');
  };
  const [importNotice, setImportNotice] = useState('');
  // Slice 7: the mint proposal answered-but-unseen after a failed
  // request (see onAnswerPlaceMint). Cleared when the flag empties.
  const [dismissedMint, setDismissedMint] = useState('');
  // Reset the local answer-memory once the server flag actually clears,
  // so the NEXT proposal of any name is heard again (review #607).
  const mintKey = (m: { name: string; descriptor: string }) =>
    `${m.name}\u0000${m.descriptor}`;
  useEffect(() => {
    if (!state?.pendingMint && dismissedMint) setDismissedMint('');
  }, [state?.pendingMint, dismissedMint]);
  const [showSidebar, setShowSidebar] = useState(false);
  // Main Settings → Model Settings opens the page-level Change model sheet.
  // It lives outside the sidebar so closing the phone/tablet drawer cannot
  // hide it (a fixed overlay inside a visibility:hidden ancestor is hidden).
  const [modelSheetSignal, setModelSheetSignal] = useState(0);
  const [showTheme, setShowTheme] = useState(false);
  const [showPersona, setShowPersona] = useState(false);
  const [showPicker, setShowPicker] = useState(false);
  // Desktop composer folder modals (PR 1a): the Chat Management menu's
  // Context budget and Turn Into a Story, same screens ChatTools opens.
  const [showBudget, setShowBudget] = useState(false);
  const [showStory, setShowStory] = useState(false);
  // Unified-cast UI: which participant the sidebar is scoped to, the add-picker,
  // and the focused participant's realism (null = use the default host snapshot).
  const [focusedId, setFocusedId] = useState<string | null>(null);
  const [focusRealism, setFocusRealism] = useState<Realism | null>(null);

  const canMic = !!voice?.sttAvailable && typeof window !== 'undefined' && window.isSecureContext;

  // Scope the sidebar to a cast participant. Host (and lite guests) use the main
  // realism snapshot; other members fetch their own.
  const focusParticipant = useCallback(async (id: string) => {
    setFocusedId(id);
    const member = state?.cast?.find((c) => c.id === id);
    if (!member || member.isHost || !member.realismEnabled) {
      setFocusRealism(null);
      return;
    }
    try {
      setFocusRealism(await api.get<Realism>(`/api/chat/participant/${id}/realism`));
    } catch {
      setFocusRealism(null);
    }
  }, [state?.cast]);

  // Keep a focused member's realism live as the chat updates.
  useEffect(() => {
    if (focusedId) void focusParticipant(focusedId);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [toolsBump]);

  // `/join --full` (and ambiguous `/join`) parks a picker on the Dart side.
  useEffect(() => {
    if (state?.pendingPicker != null) setShowPicker(true);
  }, [state?.pendingPicker]);

  // Esc closes drawers (message edit owns its own Esc + dirty confirm).
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      if (editTarget) return; // MessageEditModal handles Escape
      if (showSidebar) setShowSidebar(false);
      else if (showSessions) setShowSessions(false);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [editTarget, showSidebar, showSessions, setShowSessions]);

  // Drag the insight sidebar's left edge to resize it (clamped 260–560px),
  // persisting the chosen width. Dragging left widens (handle is on the left).
  const startAsideResize = (e: ReactMouseEvent) => {
    e.preventDefault();
    const startX = e.clientX;
    const startW = asideWidth;
    const onMove = (ev: MouseEvent) => {
      setAsideWidth(Math.min(560, Math.max(260, startW + (startX - ev.clientX))));
    };
    const onUp = () => {
      document.removeEventListener('mousemove', onMove);
      document.removeEventListener('mouseup', onUp);
      setAsideWidth((w) => {
        try { localStorage.setItem('fpai.asideWidth', String(w)); } catch { /* ignore */ }
        return w;
      });
    };
    document.addEventListener('mousemove', onMove);
    document.addEventListener('mouseup', onUp);
  };

  // Speaker lookup for per-message avatars/names. Memoized on the cast array
  // (which only changes identity when state refetches) so its stability
  // carries into the memoized TranscriptRows — a fresh Map every render was
  // enough to defeat that memo entirely. Hook, so it must sit above the
  // early returns.
  const castById = useMemo(
    () => new Map((state?.cast ?? []).map((c) => [c.id, c])),
    [state?.cast],
  );
  // Mood on the character: the level, the Drama and the desktop's colours
  // for the mode this page paints, for the insight panel and the bubbles.
  const paintedMode = usePaintedThemeMode();
  const moodLevel = state?.moodOnCharacter;
  const moodDrama = state?.moodDrama;
  const moodPaintsWire = state?.moodPaints;
  const moodLook = useMemo(
    () => moodLookOf({ moodOnCharacter: moodLevel, moodDrama }),
    [moodLevel, moodDrama],
  );
  const moodPaints = useMemo(() => moodPaintsOf(moodPaintsWire, paintedMode), [moodPaintsWire, paintedMode]);

  if (!state || opening || switching || state.isLoadingSession) {
    if (loadError && !opening) {
      return (
        <div className="page centered-col">
          <p className="muted">⚠️ {loadError}</p>
          <button className="primary" onClick={() => void refresh()}>
            Try again
          </button>
        </div>
      );
    }
    return <div className="centered"><div className="spinner" /></div>;
  }

  const cast = state.cast ?? [];
  const showCastBar = state.isGroupMode || cast.length > 1;
  const guestActivity = state.guestActivity;
  const composerNotice = guestActivity?.atComposer ? guestActivity : null;
  // One Director setting to the app, then a refresh (or the failure shown).
  const postDirector = (path: string, body: object, what: string) => {
    api
      .post(`/api/chat/director/${path}`, body)
      .then(() => refresh())
      .catch((e) => reportActionFailure(what, e));
  };
  // A chat is active if there's a cast (group or 1:1) or a host character.
  // (In a group, state.character is null — the cast carries the participants.)
  if (cast.length === 0 && !state.character) {
    return (
      <div className="page centered-col">
        <p className="muted">No character selected.</p>
        <button className="primary" onClick={() => navigate('/')}>
          Choose a character
        </button>
      </div>
    );
  }

  const lastIndex = state.messages.length - 1;
  const multiCast = cast.length > 1;
  // The focused participant (sidebar scope + header avatar); default to the
  // host, else the first cast member.
  const focused = cast.find((c) => c.id === focusedId) ?? cast.find((c) => c.isHost) ?? cast[0];
  const title = state.chatTitle || state.character?.name || 'Chat';
  // Edit opens the library card for the 1:1 host or a scene guest, and the
  // group's own copy for a group member (the member editor).
  const editId = !state.isGroupMode ? focused?.dbId ?? state.character?.id : undefined;
  const editPath = state.isGroupMode
    ? focused?.dbId && state.groupId
      ? `/groups/${state.groupId}/members/${focused.dbId}/edit`
      : undefined
    : editId
      ? `/edit/${editId}`
      : undefined;
  // A lite scene guest has no realism of its own. Falling through to
  // `state.realism` here showed the HOST's bond/trust/needs under the
  // guest's name; desktop shows a 'Lite NPC' banner instead.
  const focusedMember = focusedId ? cast.find((c) => c.id === focusedId) : undefined;
  const focusedIsLiteGuest = !!focusedMember?.isLite;
  const realismForPanel = focusRealism ?? state.realism;

  // The cast bar and the Director strip live in the sidebar cards, as the
  // desktop window arranges them (PR 1a wide, PR 1b every width). Same
  // elements, same props.
  const castBar = (
    <CastBar
      cast={cast}
      focusedId={focusedId}
      busy={state.isGenerating}
      settling={!!state.isSettlingTurn}
      guestStatus={composerNotice ? null : guestActivity?.status ?? null}
      guestIsError={guestActivity?.isError ?? false}
      pendingDetection={state.pendingDetection ?? null}
      onFocus={focusParticipant}
      onAdd={() => setShowPicker(true)}
      onCommand={sendMessage}
      onSetAway={(id, away) => {
        api
          .post('/api/chat/cast/away', { id, away })
          .then(() => refresh())
          .catch((e) => reportActionFailure(away ? 'mark them away' : 'bring them back', e));
      }}
      // 1:1 holds a Scene Guest like an `@name` would; the host answers by
      // default, so their pill releases the hold (the service's rule).
      onQueue={(id, queue) => {
        api
          .post('/api/chat/cast/queue', { id, queue })
          .then(() => refresh())
          .catch((e) => reportActionFailure(queue ? 'queue them next' : 'cancel the queue', e));
      }}
      canRemoveMember={state.director?.canRemoveMember ?? true}
    />
  );
  const director = state.director && (state.isGroupMode || cast.length > 1) ? (
    <DirectorStrip
      director={state.director}
      busy={state.isGenerating}
      onCommand={sendMessage}
      cueMembers={cast.filter((c) => !c.isHost && c.canQueue !== false)}
      hasUnavailableFacilitators={cast.some((c) => c.canQueue === false)}
      queuedMemberId={cast.find((c) => c.queued)?.id ?? null}
      onCueQueue={(id, queue) => {
        api
          .post('/api/chat/cast/queue', { id, queue })
          .then(() => refresh())
          .catch((e) => reportActionFailure(queue ? 'queue them next' : 'cancel the queue', e));
      }}
      onAutoPlay={(on) => postDirector('autoplay', { on }, 'change auto-chat')}
      onPauseAutoPlay={() =>
        postDirector('autoplay', { on: false, pause: true }, 'pause auto-chat')
      }
      onDelay={(seconds) => postDirector('delay', { seconds }, 'change the auto-chat delay')}
      onGoal={(text) => postDirector('goal', { text }, 'change the scene goal')}
      onClearWhisper={(id) => postDirector('whisper', { id, text: '' }, 'clear the whisper')}
      onTurnBudget={(turns) => postDirector('budget', { turns }, 'change the auto-chat run')}
    />
  ) : null;
  // One sidebar at every width (PR 1b): the desktop window's card tree.
  // ≥1024 it sits beside the chat; below that the same tree lives in the
  // drawer below (full screen on a phone, 380px slide-over on a tablet).
  const sidebar = realismForPanel ? (
    <ChatSidebar
      realism={realismForPanel}
      moodLook={moodLook}
      moodPaints={moodPaints}
      focusedIsLiteGuest={focusedIsLiteGuest}
      lorebook={state.lorebook}
      groupLorebookUnreadable={state.groupLorebookUnreadable}
      loreTokens={state.loreTokens}
      loreBudget={state.loreBudget}
      loreOverflow={state.loreOverflow}
      draft={draft}
      authorNote={state.authorNote ?? ''}
      authorNoteDepth={state.authorNoteDepth ?? 4}
      authorNoteEnabled={state.authorNoteEnabled ?? true}
      onSaveAuthorNote={saveAuthorNote}
      characterId={focused?.dbId ?? state.character?.id ?? ''}
      expressionLabel={state.expressionLabel}
      isGroup={state.isGroupMode ?? false}
      focusedIsHost={focused?.isHost ?? !state.isGroupMode}
      focusedAvatarUrl={focused?.avatarUrl}
      focusedPlaceholderPortrait={focused?.placeholderPortrait}
      portraitMemberId={focusedId ?? focused?.id ?? null}
      toolsKey={toolsBump}
      focusedId={focusedId}
      groupId={state.groupId ?? null}
      onCommand={sendMessage}
      toolSupport={state.toolSupport}
      castBar={showCastBar ? castBar : undefined}
      focusedName={state.isGroupMode && cast.length > 1 ? focused?.name : undefined}
      portraitName={focused?.name ?? title}
      director={director}
      onEditCharacter={editPath ? () => navigate(editPath) : undefined}
      onChatSettings={() => setShowTheme(true)}
      onOpenOverlay={() => setShowSidebar(false)}
      // A Growth or Journal receipt pill seeking the transcript, as the
      // desktop sidebar's chips do. Below 1024 the sidebar is a drawer over
      // the chat, so the jump closes it — a seek the reader cannot see is
      // not a seek. The desktop column stays open, like the app's does.
      onJumpToMessage={(index) => {
        find.revealIndex(index);
        if (!isDesktop) setShowSidebar(false);
      }}
      onModelSettings={() => setModelSheetSignal((n) => n + 1)}
    />
  ) : null;

  // Slice 7: hide a mint the author already answered locally until the
  // server flag actually clears or a DIFFERENT name arrives (a failed
  // POST must not reopen the modal on every poll — review #607).
  const visibleMint =
    state.pendingMint && mintKey(state.pendingMint) !== dismissedMint
      ? state.pendingMint
      : null;

  return (
    <div className="chat-layout">
      <div className="chat-view">
        {/* The Setting place's picture, under everything else. */}
        <SceneBackdrop backdrop={parseSceneBackdrop(state.sceneBackdrop)} />
        {/* The story-clock sky under the weather, its sun and moon over it. */}
        <SceneSkyCanvas player={sky} layer="under" />
        {/* The Ambient Stage's moving weather, behind every other child. */}
        <SceneEffectsCanvas scene={state.scene} generating={sceneGenerating} onFlash={sceneSound.onFlash} />
        <SceneSkyCanvas player={sky} layer="over" />
        <ChatHeader
          title={title}
          focused={focused}
          isGroupMode={state.isGroupMode ?? false}
          expressionLabel={state.expressionLabel}
          characterId={state.character?.id}
          cast={cast}
          groupLine={
            state?.isGroupMode
              ? `${cast.length} character${cast.length === 1 ? '' : 's'}${
                  groupTurnOrder ? ` • ${turnOrderLabel(groupTurnOrder)}` : ''
                }`
              : undefined
          }
          onBack={leaveChat}
          onToggleSidebar={toggleSidebar}
        />

        <ExitUndoBar
          undo={state.exitUndo ?? null}
          onUndo={() => {
            api
              .post('/api/chat/exit-undo')
              .then(() => refresh())
              .catch((e) => reportActionFailure('undo that exit', e));
          }}
        />

        <ChatNotices
          importNotice={importNotice}
          onDismissImport={() => setImportNotice('')}
          sendError={sendError}
          onRetrySend={() => void retrySend()}
          onDismissSendError={() => setSendError(null)}
          actionError={actionError}
          onDismissActionError={() => setActionError(null)}
          stoppedReply={state.stoppedReply ?? null}
          onRetryStopped={() => void regenerate()}
          onDismissStopped={() => void dismissStoppedReply()}
        />
        <GenPresetChatToast />
        {state.absencePhrase && state.sessionId && !absenceDismissed.has(state.sessionId) && (
          <div className="absence-banner">
            <span className="absence-banner-icon">🕰️</span>
            <div className="absence-banner-body">
              <div className="absence-banner-title">
                It's been {state.absencePhrase} — where we left off:
              </div>
              {state.summary?.trim() ? (
                <div className="absence-banner-recap">{state.summary.trim()}</div>
              ) : null}
            </div>
            <button
              className="absence-banner-close"
              aria-label="Dismiss"
              onClick={() =>
                setAbsenceDismissed((prev) => new Set(prev).add(state.sessionId!))
              }
            >
              ✕
            </button>
          </div>
        )}
        <div className="chat-find-host">
          <FindSurfaceContext.Provider value={find.surface}>
            <ChatMessageList
              sessionId={state.sessionId}
              messages={state.messages}
              castById={castById}
              multiCast={multiCast}
              isDesktop
              moodLook={moodLook}
              moodPaints={moodPaints}
              liveMood={state.realism ? { emotion: state.realism.emotion, intensity: state.realism.emotionIntensity, held: state.realism.emotionHeld ?? 0 } : null}
              lastIndex={lastIndex}
              busy={state.isGenerating}
              settling={!!state.isSettlingTurn}
              regenerableHostBelowGuests={state.regenerableHostBelowGuests ?? null}
              streaming={streaming}
              streamingScenarioProse={streamingScenarioProse}
              followStreamingReplies={followStreamingReplies}
              genStatus={state.isGenerating ? genStatus : null}
              scrollRef={scrollRef}
              onScroll={onTranscriptScroll}
              canSpeak={!!voice?.ttsEnabled}
              onBeginEdit={beginEdit}
              onSwipe={swipe}
              onRegenerate={regenerate}
              lookupWeb={!!state.lookupSources?.web}
              lookupWiki={!!state.lookupSources?.wiki}
              onContinue={continueGen}
              onFork={fork}
              onDelete={del}
              onReprocess={setReprocessIndex}
              onRevert={revertNeeds}
              greetCount={state.totalGreetings}
              greetingIndex={state.greetingIndex}
              onVariantPicked={refresh}
              onActionFailed={reportActionFailure}
              revealTarget={find.reveal}
            />
          </FindSurfaceContext.Provider>
          {find.open && (
            <FindBar
              value={find.query}
              onValue={find.setQuery}
              regexOn={find.regexOn}
              onToggleRegex={find.toggleRegex}
              caseOn={find.caseOn}
              onToggleCase={find.toggleCase}
              waiting={find.waiting}
              bad={find.bad}
              slow={find.slow}
              counter={find.counter}
              wildcardChip={find.wildcardChip}
              onStep={find.step}
              onClose={find.close}
            />
          )}
        </div>

        {evaluationView.error && <p role="alert">{evaluationView.error}</p>}
        <ProcessingOverlay minimized={evaluationView.minimized} onMinimizedChange={evaluationView.change} saving={evaluationView.saving} p={processing} onCancel={cancelRealism} onSkipObjective={skipObjectiveCheck} />

        {imageProg && (
          <div className="image-progress-card">
            {imageProg.preview && (
              <img className="image-progress-preview" src={imageProg.preview} alt="generating" />
            )}
            <div className="image-progress-bar">
              <div
                className={`image-progress-fill${imageProg.progress == null ? ' indeterminate' : ''}`}
                style={imageProg.progress != null ? { width: `${Math.round(imageProg.progress * 100)}%` } : undefined}
              />
            </div>
            <span className="muted small">
              {imageProg.progress != null
                ? `Painting… ${Math.round(imageProg.progress * 100)}%`
                : 'Painting…'}
            </span>
          </div>
        )}

        {composerNotice?.status && (
          <div
            className={`cast-banner${composerNotice.isError ? ' error' : ''}`}
            role={composerNotice.isError ? 'alert' : 'status'}
          >
            {composerNotice.status}
          </div>
        )}
        <ChatComposer
          onSend={sendMessage}
          onStop={stop}
          isGenerating={session.replying}
          isSettlingTurn={!!state.isSettlingTurn}
          isSendWaitingOnSettle={!!state.isSendWaitingOnSettle}
          canMic={canMic}
          autoSendMic={!!voice?.autoSendTranscription}
          onDraftChange={setDraft}
          cast={cast}
          impersonateFill={impersonateFill}
          onImpersonate={(prefix) => {
            api
              .post('/api/chat/impersonate', { prefix })
              .catch((e) => reportActionFailure('write your line for you', e));
          }}
          apiReady={state.llmReady !== false}
          apiHint={state.llmHint}
          directing={!!state.director?.directing}
          draftBox={draftBox}
          isDesktop
          onPersona={() => setShowPersona(true)}
          folderItems={[
            {
              label: 'Conversations ▾',
              className: 'conversations-btn',
              onClick: openSessions,
            },
            {
              label: '📊 Context budget — what the model was sent',
              className: 'budget-link',
              onClick: () => setShowBudget(true),
            },
            {
              label: 'Turn Into a Story',
              onClick: () => setShowStory(true),
            },
          ]}
          nextName={state.isGroupMode ? cast.find((c) => c.isNext)?.name : undefined}
          onNextTurn={
            state.isGroupMode
              ? () =>
                  api
                    .post('/api/chat/host-turn', {})
                    .catch((e) => reportActionFailure('advance the turn', e))
              : undefined
          }
        />
      </div>

      {/* The sidebar beside the chat at ≥1024. The 1024px here is the same
          line `.chat-aside`'s media query draws; below it the same tree is
          in the drawer, and a hidden mount would still run every fetch. */}
      {isDesktop && showAside && sidebar && (
        <aside className="chat-aside chat-sidebar" style={{ width: asideWidth }}>
          <div className="aside-resizer" onMouseDown={startAsideResize} title="Drag to resize" />
          {sidebar}
        </aside>
      )}

      {/* Below 1024 the same ChatSidebar tree: full screen on a phone, a
          380px slide-over on a tablet. Closing it keeps its scroll spot. */}
      {!isDesktop && sidebar && (
        <ChatSidebarDrawer
          open={showSidebar}
          title={title}
          mode={isPhone ? 'full' : 'slide'}
          onClose={() => setShowSidebar(false)}
        >
          {sidebar}
        </ChatSidebarDrawer>
      )}

      {/* The Change model sheet (Main Settings → Model Settings) is a page
          overlay, not a sidebar child: on phone/tablet the drawer closes
          before it opens. The chip itself stays hidden; the host carries no
          aria-hidden, so the dialog stays in the accessibility tree. */}
      <div className="model-sheet-host">
        <ChatModelSwitcher openSignal={modelSheetSignal} />
      </div>

      {showSessions && (
        <ConversationsDrawer
          sessions={sessions}
          loading={loadingSessions}
          activeSessionId={state.sessionId}
          onLoad={(id) =>
            loadSession(id).catch((e) => reportActionFailure('open that conversation', e))
          }
          onNew={() =>
            newChat().catch((e) => reportActionFailure('start a new chat', e))
          }
          onDelete={async (id) => {
            try {
              await api.post('/api/chat/session', {
                action: 'delete',
                sessionId: id,
                startReplacement: id === state.sessionId,
              });
            } catch (e) {
              setShowSessions(false);
              reportActionFailure('delete that conversation', e);
              return;
            }
            await openSessions();
            await refresh();
          }}
          onClose={() => setShowSessions(false)}
          exportTitle={title}
          canExport={state.messages.length > 0}
          canImport={!state.isGenerating && !state.isSettlingTurn}
          onImported={(message) => {
            setShowSessions(false);
            setImportNotice(message);
            void refresh();
          }}
        />
      )}

      {showBudget && <ContextBudgetModal onClose={() => setShowBudget(false)} />}
      {showStory && (
        <StoryToolsModal
          onClose={() => setShowStory(false)}
          focusedId={focusedId}
          reloadKey={toolsBump}
          roster={cast.filter((c) => c.dbId).map((c) => ({ name: c.name, dbId: c.dbId }))}
        />
      )}

      {showTheme && (
        <div className="drawer-backdrop" onClick={() => setShowTheme(false)}>
          <div className="settings-drawer" onClick={(e) => e.stopPropagation()}>
            <div className="drawer-head">
              <span>Chat settings</span>
              <button className="link-btn" onClick={() => setShowTheme(false)}>Close</button>
            </div>
            {state.promptSource && (
              <PromptSourceSettings
                state={state.promptSource}
                onDone={refresh}
                onFailed={reportActionFailure}
              />
            )}
            <ChatGenerationSection />
            <ChatThemeSettings
              overrides={state.themeOverrides ?? null}
              onSave={async (overrides) => {
                setShowTheme(false);
                await saveTheme(overrides);
              }}
            />
          </div>
        </div>
      )}

      <ChatOverlays
        showPicker={showPicker}
        pickerFull={state?.pendingPicker?.full ?? false}
        pickerFilter={state?.pendingPicker?.filter ?? ''}
        onPick={(name, full) => {
          void sendMessage(`/join ${full ? '--full ' : ''}${name}`);
        }}
        onClosePicker={() => {
          setShowPicker(false);
          void api.post('/api/chat/guest-picker/dismiss', {}).catch(() => {});
        }}
        editTarget={editTarget}
        onCancelEdit={() => setEditTarget(null)}
        onSaveEdit={saveEdit}
        showPersona={showPersona}
        onClosePersona={() => setShowPersona(false)}
        onPersonaChanged={refresh}
        reprocessIndex={reprocessIndex}
        messages={state.messages}
        onSubmitReprocess={submitReprocess}
        onSubmitReprocessFeelings={submitReprocessFeelings}
        onCloseReprocess={() => setReprocessIndex(null)}
        chance={chance}
        onReveal={revealFate}
        onAccept={acceptFate}
        placeMint={visibleMint}
        onAnswerPlaceMint={async (action) => {
          // One attempt, one answer: the modal closes on the tap. If the
          // request then fails (network), the server flag is still set —
          // re-showing it every poll is the nag loop review #607 caught.
          // The next DIFFERENT proposal, or a chat reopen, speaks again.
          if (state.pendingMint) setDismissedMint(mintKey(state.pendingMint));
          try {
            const res = await api.post<{ ok?: boolean; error?: string }>(
              '/api/chat/place-mint',
              { action },
            );
            if (!res.ok && res.error) setImportNotice(res.error);
          } catch (e) {
            setImportNotice(e instanceof Error ? e.message : String(e));
          }
        }}
        placeMove={state.pendingPlaceMove ?? null}
        onAnswerPlaceMove={(accept) =>
          void api.post('/api/chat/place-move', { accept }).catch(() => {})
        }
        imagePromptReview={state.imagePromptReview}
        pendingSkip={state.pendingSkip ?? null}
        milestone={state.milestone ?? null}
        pendingConfirm={pendingConfirm}
        onConfirmPending={confirmPending}
        onCancelPending={cancelPending}
      />
      {state.promptSource?.picker && (
        <PromptSourcePickerModal
          picker={state.promptSource.picker}
          onDone={refresh}
          onFailed={reportActionFailure}
        />
      )}
    </div>
  );
}
