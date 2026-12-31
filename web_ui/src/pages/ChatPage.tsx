// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useEffect, useMemo, useRef, useState, type MouseEvent as ReactMouseEvent } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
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
import { resolveFocusedId } from '../chatFocus';

import { ChatSessionId } from './chat/ChatSessionId';

export function ChatPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const { isDesktop, isPhone } = useLayout();
  const followStreamingReplies = useFollowStreamingReplies();
  const evaluationView = useEvaluationView();
  useUserMessageSide();
  const session = useChatSession();
  const send = useChatSend(session.refresh, session.state?.sessionId ?? null);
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
  const sceneSound = useSceneSound(state?.scene);
  const sceneGenerating = !!state?.isGenerating || !!state?.isSettlingTurn || streaming !== '';
  const sky = useSceneSky(state?.scene, sceneGenerating);

  const [absenceDismissed, setAbsenceDismissed] = useState<Set<string>>(new Set());
  const lastTranscriptMsg = state?.messages?.[state.messages.length - 1];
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
  const consumedArchiveJump = useRef<string | null>(null);
  const revealArchiveIndex = find.revealIndex;
  const archiveJump = (location.state as { archiveJump?: { sessionId: string; index: number } } | null)?.archiveJump;
  useEffect(() => {
    if (!archiveJump || consumedArchiveJump.current === location.key ||
        !state || state.sessionId !== archiveJump.sessionId || opening || switching ||
        state.isLoadingSession || state.isBackfillingHistory || state.hasOlderHistory) return;
    consumedArchiveJump.current = location.key;
    if (state.messages.some((m) => m.index === archiveJump.index)) {
      revealArchiveIndex(archiveJump.index);
    }
  }, [archiveJump, state, opening, switching, location.key, revealArchiveIndex]);
  const [draft, setDraft] = useState('');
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
  const [asideWidth, setAsideWidth] = useState<number>(() => {
    const v = typeof localStorage !== 'undefined' ? localStorage.getItem('fpai.asideWidth') : null;
    const n = v ? parseInt(v, 10) : NaN;
    return Number.isFinite(n) ? Math.min(560, Math.max(260, n)) : 320;
  });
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
  const [dismissedMint, setDismissedMint] = useState('');
  const mintKey = (m: { name: string; descriptor: string }) =>
    `${m.name}\u0000${m.descriptor}`;
  useEffect(() => {
    if (!state?.pendingMint && dismissedMint) setDismissedMint('');
  }, [state?.pendingMint, dismissedMint]);
  const [showSidebar, setShowSidebar] = useState(false);
  const [modelSheetSignal, setModelSheetSignal] = useState(0);
  const [showTheme, setShowTheme] = useState(false);
  const [showPersona, setShowPersona] = useState(false);
  const [showPicker, setShowPicker] = useState(false);
  const [showBudget, setShowBudget] = useState(false);
  const [showStory, setShowStory] = useState(false);
  const [reviewSession, setReviewSession] = useState<string | null>(null);
  const checkingProse = reviewSession !== null && reviewSession === state?.sessionId;
  const [pinnedId, setPinnedId] = useState<string | null>(null);
  const [focusRealism, setFocusRealism] = useState<Realism | null>(null);

  useEffect(() => {
    setShowTheme(false);
    setShowPersona(false);
    setShowPicker(false);
    setShowBudget(false);
    setShowStory(false);
    setReviewSession(null);
  }, [state?.sessionId]);

  // The sidebar follows the speaker until a chip is tapped, then the tapped
  // member until the next turn starts (desktop `focusedChatParticipant`).
  const focusedId = useMemo(
    () => resolveFocusedId(state?.cast ?? [], pinnedId, state?.activeSpeakerId),
    [state?.cast, state?.activeSpeakerId, pinnedId],
  );
  const focusedMemberInfo = useMemo(() => {
    const member = (state?.cast ?? []).find((c) => c.id === focusedId);
    return member
      ? { id: member.id, isHost: member.isHost, realismEnabled: member.realismEnabled }
      : null;
  }, [state?.cast, focusedId]);
  const focusedMemberId = focusedMemberInfo?.id ?? null;
  const focusedMemberIsHost = focusedMemberInfo?.isHost;
  const focusedMemberRealism = focusedMemberInfo?.realismEnabled;
  const seenRef = useRef({
    count: state?.messages?.length ?? 0,
    generating: !!state?.isGenerating,
    sessionId: state?.sessionId ?? null,
  });
  useEffect(() => {
    const prev = seenRef.current;
    const next = {
      count: state?.messages?.length ?? 0,
      generating: !!state?.isGenerating,
      sessionId: state?.sessionId ?? null,
    };
    seenRef.current = next;
    const newTurn = next.generating && !prev.generating;
    if (pinnedId && (next.count !== prev.count || newTurn || next.sessionId !== prev.sessionId)) {
      setPinnedId(null);
    }
  }, [state?.messages?.length, state?.isGenerating, state?.sessionId, pinnedId]);

  const canMic = !!voice?.sttAvailable && typeof window !== 'undefined' && window.isSecureContext;

  const focusParticipant = useCallback((id: string) => setPinnedId(id), []);

  useEffect(() => {
    let cancelled = false;
    if (focusedMemberId == null || focusedMemberIsHost !== false || focusedMemberRealism !== true) {
      setFocusRealism(null);
      return () => {
        cancelled = true;
      };
    }
    void (async () => {
      try {
        const r = await api.get<Realism>(`/api/chat/participant/${focusedMemberId}/realism`);
        if (!cancelled) setFocusRealism(r);
      } catch {
        if (!cancelled) setFocusRealism(null);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [focusedMemberId, focusedMemberIsHost, focusedMemberRealism, toolsBump]);

  useEffect(() => {
    if (state?.pendingPicker != null) setShowPicker(true);
  }, [state?.pendingPicker]);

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

  const castById = useMemo(
    () => new Map((state?.cast ?? []).map((c) => [c.id, c])),
    [state?.cast],
  );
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
  const postDirector = (path: string, body: object, what: string) => {
    api
      .post(`/api/chat/director/${path}`, body)
      .then(() => refresh())
      .catch((e) => reportActionFailure(what, e));
  };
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
  const focused = cast.find((c) => c.id === focusedId) ?? cast.find((c) => c.isHost) ?? cast[0];
  const title = state.chatTitle || state.character?.name || 'Chat';
  const editId = !state.isGroupMode ? focused?.dbId ?? state.character?.id : undefined;
  const editPath = state.isGroupMode
    ? focused?.dbId && state.groupId
      ? `/groups/${state.groupId}/members/${focused.dbId}/edit`
      : undefined
    : editId
      ? `/edit/${editId}`
      : undefined;
  const focusedIsLiteGuest = !!focused?.isLite;
  const realismForPanel = focusRealism ?? state.realism;

  const castBar = (
    <CastBar
      cast={cast}
      focusedId={focused?.id ?? null}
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
      savingAuthorNote={send.savingAuthorNote}
      onSaveAuthorNote={saveAuthorNote}
      characterId={focused?.dbId ?? state.character?.id ?? ''}
      expressionLabel={state.expressionLabel}
      isGroup={state.isGroupMode ?? false}
      focusedIsHost={focused?.isHost ?? !state.isGroupMode}
      focusedAvatarUrl={focused?.avatarUrl}
      focusedPlaceholderPortrait={focused?.placeholderPortrait}
      portraitMemberId={focusedId}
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
      onJumpToMessage={(index) => {
        find.revealIndex(index);
        if (!isDesktop) setShowSidebar(false);
      }}
      onModelSettings={() => setModelSheetSignal((n) => n + 1)}
    />
  ) : null;

  const visibleMint =
    state.pendingMint && mintKey(state.pendingMint) !== dismissedMint
      ? state.pendingMint
      : null;

  return (
    <ChatSessionId.Provider key={state.sessionId} value={state.sessionId ?? null}>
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
              onCloseSlopCheck={checkingProse ? () => setReviewSession(null) : undefined}
              onPhraseApplied={() => void refresh()}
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
              .post('/api/chat/impersonate', { prefix, sessionId: state.sessionId })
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
              label: 'Manage Chats',
              className: 'conversations-btn',
              onClick: openSessions,
            },
            {
              label: '📊 Context budget — what the model was sent',
              className: 'budget-link',
              onClick: () => setShowBudget(true),
            },
            {
              label: checkingProse ? 'Hide Slop Check' : 'Slop Check',
              onClick: () => setReviewSession(checkingProse ? null : state.sessionId ?? null),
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
          onDelete={async (ids) => {
            const deletingCurrent = state.sessionId !== null && ids.includes(state.sessionId);
            await api.post('/api/chat/session', {
              action: 'delete-many',
              sessionIds: ids,
              startReplacement: true,
            });
            await openSessions();
            await refresh();
            if (deletingCurrent) setShowSessions(false);
          }}
          onRename={async (id, name, description) => {
            await api.post('/api/chat/session', { action: 'rename', sessionId: id, name, description });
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
    </ChatSessionId.Provider>
  );
}
