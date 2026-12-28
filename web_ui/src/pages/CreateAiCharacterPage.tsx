// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// AI character creator — a stepped wizard (Mode → Details → Output → Generate
// → Greetings → Realism → Review) mirroring the desktop creator's three modes
// (Quick / Guided / Automated). All three feed the same headless generator via
// POST /api/chargen/create; the per-mode field assembly lives in chargenForm.ts
// so a web-created card matches a desktop one. Progress streams over the
// WebSocket hub; the saved character then opens on the Greetings step
// (?greetings=<id>, so a reload keeps it), and Save & Finish on the Review
// step closes the creator at Home.

import { usePendingVoice } from '../components/voiceMedia/voiceCreationApi';
import { accentConflict, type ZonosAccent } from '../components/ZonosAccentFields';
import { loadReviewDetail, saveFields } from '../components/aichargen/reviewApi';
import { useEffect, useRef, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { PersonaSeedNote, usePersonaSeed } from '../components/library/PersonaConvertDialogs';
import { api, ApiError } from '../api/client';
import { ChatSocket } from '../api/ws';
import { StepIndicator } from '../components/StepIndicator';
import { DEFAULT_FORM, buildPayload, type ChargenForm } from '../components/aichargen/chargenForm';
import { QuickConfig } from '../components/aichargen/QuickConfig';
import { GuidedConfig } from '../components/aichargen/GuidedConfig';
import { AutomatedConfig } from '../components/aichargen/AutomatedConfig';
import { OutputSettings } from '../components/aichargen/OutputSettings';
import { LoreContext } from '../components/aichargen/LoreContext';
import { GreetingsStep, type GreetingsStepHandle } from '../components/aichargen/GreetingsStep';
import { RealismStep, type RealismStepHandle } from '../components/aichargen/RealismStep';
import { ReviewStep, type ReviewStepHandle } from '../components/aichargen/ReviewStep';
import { GeneratingPanel } from '../components/aichargen/GeneratingPanel';
import { ModeCards } from '../components/aichargen/ModeCards';
import { ProfileStep, type ProfileStepHandle } from '../components/aichargen/ProfileStep';
import {
  continueProfile,
  loadPending,
  stopProfile,
  viewOf,
  type ProfileView,
} from '../components/aichargen/profileApi';
import { ArrowLeft, ArrowRight, CheckIcon, Sparkle } from '../components/aichargen/creatorIcons';
import { TemplatePicker } from '../components/aichargen/TemplatePicker';
import { TemplateSaveBar } from '../components/aichargen/TemplateSaveBar';
import { templateToForm } from '../components/aichargen/templateForm';
import { useTemplates, type CreatorTemplate, type TemplateStart } from '../components/aichargen/templatesApi';
import { useLayout } from '../hooks/useBreakpoint';
import { useUnsavedChanges } from '../hooks/useUnsavedChanges';
import '../styles/studio.css';
import '../styles/creator.css';
import '../styles/creator-templates.css';
import '../styles/profile.css';
import '../styles/creator-review.css';

const STEPS = ['Mode', 'Details', 'Output', 'Generate', 'Profile', 'Greetings', 'Realism', 'Review'];
const GENERATE = STEPS.indexOf('Generate');
const PROFILE = STEPS.indexOf('Profile');
const GREETINGS = STEPS.indexOf('Greetings');
const REALISM = STEPS.indexOf('Realism');
const REVIEW = STEPS.indexOf('Review');

export function CreateAiCharacterPage() {
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const urlId = params.get('greetings');
  const [createdId, setCreatedId] = useState<string | null>(urlId);
  useEffect(() => {
    if (urlId) setCreatedId(urlId);
  }, [urlId]);
  const [form, setForm] = useState<ChargenForm>(DEFAULT_FORM);
  const set = (p: Partial<ChargenForm>) => setForm((f) => ({ ...f, ...p }));
  const { isPhone } = useLayout();
  const templates = useTemplates();
  const [startedFrom, setStartedFrom] = useState<TemplateStart | null>(null);
  const loadTemplate = (t: CreatorTemplate) => {
    setForm((f) => templateToForm(t.form, f));
    setStartedFrom({ slug: t.slug, name: t.name, builtIn: t.builtIn });
  };
  const [restoring, setRestoring] = useState(() => !createdId && params.get('profile') === 'pending');
  const [pending, setPending] = useState<ProfileView | null>(null);
  const [step, setStep] = useState(() => (createdId ? GREETINGS : restoring ? PROFILE : 0));
  const [writing, setWriting] = useState(false);
  const greetings = useRef<GreetingsStepHandle>(null);
  const realism = useRef<RealismStepHandle>(null);
  const profile = useRef<ProfileStepHandle>(null);
  const review = useRef<ReviewStepHandle>(null);
  const pendingVoice = usePendingVoice(createdId ? `character:${createdId}` : undefined);
  const [voiceOverride, setVoiceOverride] = useState<{ id: string; voice: string; expected: string } | null>(null);
  const [accentEdit, setAccentEdit] = useState<{ id: string; value: ZonosAccent | null; baseline: ZonosAccent | null }>();
  const [takeBaseline, setTakeBaseline] = useState<{ draft: string; expected: string }>();
  const [conflict, setConflict] = useState<{ id: string; voice: string }>();
  const [savingVoice, setSavingVoice] = useState(false);
  const [available, setAvailable] = useState<boolean | null>(null);
  const [busy, setBusy] = useState(false);
  const [steps, setSteps] = useState<string[]>([]);
  const [error, setError] = useState('');
  const { seed: personaSeed, error: seedError } = usePersonaSeed(params);
  const withSeed = (base: ChargenForm): ChargenForm =>
    personaSeed
      ? {
          ...base,
          mode: 'quick',
          name: personaSeed.name,
          quickConcept: personaSeed.aiConcept,
          quickScenario: '',
        }
      : base;
  useEffect(() => {
    if (!personaSeed) return;
    setForm(withSeed);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [personaSeed]);
  const { prompt, leaveWithoutAsking } = useUnsavedChanges(
    (createdId != null && (voiceOverride?.id === createdId || accentEdit?.id === createdId)) ||
    (pendingVoice.pending !== null && !pendingVoice.pending.restored) || (!createdId && !pending && JSON.stringify(form) !== JSON.stringify(withSeed(DEFAULT_FORM))),
  );

  useEffect(() => {
    api.get<{ available: boolean }>('/api/chargen/status')
      .then((r) => setAvailable(r.available))
      .catch(() => setAvailable(false));
  }, []);

  useEffect(() => {
    if (!restoring) return;
    let alive = true;
    loadPending()
      .then(({ pending: p, creating }) => {
        setError('');
        if (!alive) return;
        if (p) {
          setPending(p);
          setStep(PROFILE);
        } else if (creating) {
          setBusy(true);
          setStep(GENERATE);
        } else {
          setStep(0);
          navigate('/create-ai', { replace: true });
        }
      })
      .catch((err) => {
        console.warn('[creator] the waiting profile could not be loaded', err);
        if (alive) setError('The profile could not be loaded. Check the connection, then try again.');
      })
      .finally(() => alive && setRestoring(false));
    return () => {
      alive = false;
    };
  }, [restoring, navigate]);

  useEffect(() => {
    const socket = new ChatSocket((e) => {
      if (e.event === 'chargen_status' && e.data) {
        setSteps((s) => [...s, e.data!]);
      } else if (e.event === 'chargen_profile') {
        const view = viewOf(e);
        if (!view) return;
        setBusy(false);
        setCreatedId(null);
        setPending(view);
        setStep(PROFILE);
        leaveWithoutAsking();
        navigate('/create-ai?profile=pending', { replace: true });
      } else if (e.event === 'chargen_done') {
        const id = String(e.id);
        setBusy(false);
        setCreatedId(id);
        setStartedFrom(null);
        setStep(GREETINGS);
        leaveWithoutAsking();
        navigate(`/create-ai?greetings=${encodeURIComponent(id)}`, { replace: true });
      } else if (e.event === 'chargen_error') {
        setBusy(false);
        setError(e.error || e.message || 'Generation failed');
      } else if (e.event === 'chargen_profile_stopped' && e.phase === 'complete') {
        setBusy(false);
        setStep(PROFILE);
      }
    });
    socket.connect();
    return () => socket.close();
  }, [navigate, leaveWithoutAsking]);

  const generate = async () => {
    if (!form.name.trim() || busy) return;
    setBusy(true);
    setPending(null);
    setSteps([]);
    setError('');
    try {
      await api.post('/api/chargen/create', {
        ...buildPayload(form),
        ...(personaSeed?.hasPortrait ? { portraitPersonaId: personaSeed.personaId } : {}),
        ...(personaSeed?.birthday ? { birthday: personaSeed.birthday } : {}),
      });
    } catch (e) {
      setBusy(false);
      setError(e instanceof ApiError ? e.message : 'Could not start generation');
    }
  };

  const stopRest = async () => {
    try {
      const r = await stopProfile();
      if (!r.stopped) {
        setBusy(false);
        setStep(PROFILE);
      }
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'Stop did not reach the app. Try again.');
    }
  };

  const canAdvance =
    (step !== 0 || form.name.trim().length > 0) &&
    (step !== GENERATE || !!createdId || !!pending) &&
    (step !== PROFILE || !!createdId || !!pending) &&
    (step !== GREETINGS || !!createdId) &&
    (step !== REVIEW || !!createdId);

  const nextFromProfile = async () => {
    const cur = profile.current?.current();
    if (!cur) return;
    setError('');
    if (createdId) {
      try {
        await continueProfile(cur.texts, cur.facts, createdId);
        setStep(GREETINGS);
      } catch (e) {
        setError(e instanceof ApiError ? e.message : 'The profile could not be saved. Try again.');
      }
      return;
    }
    setBusy(true);
    setSteps([]);
    setStep(GENERATE);
    try {
      await continueProfile(cur.texts, cur.facts);
    } catch (e) {
      setBusy(false);
      setStep(PROFILE);
      setError(e instanceof ApiError ? e.message : 'The rest could not be started. Try again.');
    }
  };
  const held = busy || writing || savingVoice || pendingVoice.busy;

  const toRealism = async () => {
    await greetings.current?.flush();
    setStep(REALISM);
  };
  const manual = voiceOverride?.id === createdId ? voiceOverride : null;
  const choice = pendingVoice.pending?.target === `character:${createdId}` ? pendingVoice.pending : null;
  const finishButton = useRef<HTMLButtonElement>(null);
  const resolveConflict = async (reapply: boolean | null) => {
    if (!conflict || conflict.id !== createdId || savingVoice) return;
    setSavingVoice(true);
    try {
      setConflict(undefined);
      setError('');
      if (reapply === null || (!reapply && choice && !await pendingVoice.select(null))) return;
      review.current?.updateSavedVoice(conflict.voice);
      setVoiceOverride(reapply && manual && !choice ? { ...manual, expected: conflict.voice } : null);
      setTakeBaseline(reapply && choice ? { draft: choice.draft, expected: conflict.voice } : undefined);
    } finally {
      setSavingVoice(false);
      requestAnimationFrame(() => finishButton.current?.focus());
    }
  };
  const saveAndFinish = async () => {
    if (savingVoice || pendingVoice.isChanging()) return;
    setSavingVoice(true);
    let expected: string | undefined;
    try {
      await review.current?.flush();
      if (createdId && (choice || manual || accentEdit?.id === createdId)) {
        expected = choice
          ? (takeBaseline?.draft === choice.draft ? takeBaseline.expected : review.current?.savedVoice() ?? '')
          : manual?.expected;
        await saveFields(createdId, {
          ...(choice ? { voiceCreation: choice, expectedVoice: expected } : manual ? { ttsVoice: manual.voice, expectedVoice: expected } : {}),
          ...(accentEdit?.id === createdId ? { zonosAccent: accentEdit.value, expectedAccent: accentEdit.baseline } : {}),
        });
      }
      pendingVoice.select(null, true);
      setStartedFrom(null);
      leaveWithoutAsking();
      navigate('/');
    } catch (e) {
      if (createdId && (expected !== undefined || accentEdit?.id === createdId)) {
        const fresh = await loadReviewDetail(createdId).catch(() => null);
        if (fresh && accentEdit?.id === createdId && accentConflict(accentEdit.baseline, accentEdit.value, fresh.zonosAccent)) {
          review.current?.updateSavedAccent(fresh.zonosAccent);
          setAccentEdit(undefined);
          setError('The saved accent changed. Review it, then choose your accent again.');
          return;
        } else if (fresh && expected !== undefined && fresh.ttsVoice !== expected) {
          setConflict({ id: createdId, voice: fresh.ttsVoice });
          setError('');
          return;
        }
      }
      setError(e instanceof ApiError ? e.message : 'Your last edit could not be saved. Try again.');
    } finally {
      setSavingVoice(false);
    }
  };
  const savedStep = step === GREETINGS || step === REALISM || step === REVIEW;

  return (
    <div className="page wizard studio-scope cg-scope">
      {prompt}
      <div className="cg-bar">
        <header className="page-head cg-head">
          <button type="button" className="ghost cg-library" aria-label="Library" disabled={savingVoice || pendingVoice.busy} onClick={() => navigate('/')}>
            <ArrowLeft />
            <span className="cg-library-label">Library</span>
          </button>
          <Sparkle />
          <h2>AI Character Creator</h2>
        </header>
        <StepIndicator steps={STEPS} current={step} onJump={held ? undefined : setStep} variant="porch" />
      </div>

      <div className="cg-content">
        <div
          className={`cg-column${step === 0 ? ' cg-column-mode' : ''}${
            step === REVIEW ? ' cg-column-review' : ''
          }`}
        >
          {personaSeed && <PersonaSeedNote seed={personaSeed} />}
          {seedError && <p className="error">{seedError}</p>}

          {available === false && (
            <p className="muted">No LLM backend is ready — start or connect a model on the Models page first.</p>
          )}

          <div className="wizard-body" aria-busy={savingVoice} ref={(node) => { if (node) node.inert = savingVoice || pendingVoice.busy; }}>
            {step === 0 && (
              <div className="cg-config">
                <div className="cg-intro">
                  <h2>How do you want to create?</h2>
                  <p>
                    {isPhone
                      ? 'Pick a template, or a mode to start blank.'
                      : 'Choose the creation mode that fits your workflow.'}
                  </p>
                </div>
                <label className="cg-field">
                  <span className="cg-field-label">Name</span>
                  <input value={form.name} onChange={(e) => set({ name: e.target.value })} placeholder="e.g. Aria Vale" />
                </label>
                <TemplatePicker
                  templates={templates.templates}
                  error={templates.error}
                  onRetry={() => void templates.reload()}
                  selected={startedFrom?.slug ?? null}
                  onLoad={loadTemplate}
                  onRenamed={(from, to) => {
                    setStartedFrom((s) => (s?.slug === from ? to : s));
                    void templates.reload();
                  }}
                  onDeleted={(slug) => {
                    setStartedFrom((s) => (s?.slug === slug ? null : s));
                    void templates.reload();
                  }}
                />
                <ModeCards mode={form.mode} onPick={(mode) => set({ mode })} />
                <label className="cg-field cg-toggle">
                  <input type="checkbox" checked={form.nsfw} onChange={(e) => set({ nsfw: e.target.checked })} />
                  <span>Allow mature content</span>
                </label>
              </div>
            )}

            {step === 1 && form.mode === 'quick' && <QuickConfig form={form} set={set} />}
            {step === 1 && form.mode === 'guided' && <GuidedConfig form={form} set={set} />}
            {step === 1 && form.mode === 'automated' && <AutomatedConfig form={form} set={set} />}
            {step === 1 && <LoreContext form={form} set={set} />}

            {step === 2 && <OutputSettings form={form} set={set} />}
            {step === 2 && (
              <TemplateSaveBar
                form={form}
                templates={templates.templates}
                startedFrom={startedFrom}
                onSaved={(to) => {
                  setStartedFrom(to);
                  void templates.reload();
                }}
              />
            )}

            {step === GENERATE && (
              <div className="cg-config">
                {busy ? (
                  <GeneratingPanel steps={steps} onStop={pending ? () => void stopRest() : undefined} />
                ) : (
                  <>
                    <div className="cg-card cg-review">
                      <div><span className="cg-review-key">Name</span><div>{form.name || '—'}</div></div>
                      <div><span className="cg-review-key">Mode</span><div style={{ textTransform: 'capitalize' }}>{form.mode}</div></div>
                      <div><span className="cg-review-key">Mature content</span><div>{form.nsfw ? 'On' : 'Off'}</div></div>
                      <div><span className="cg-review-key">Lorebook</span><div>{form.generateLorebook ? `${form.loreDepth}` : 'Off'}</div></div>
                    </div>
                    <button
                      className="primary cg-generate"
                      disabled={!form.name.trim() || available === false}
                      onClick={generate}
                    >
                      ✨ Generate character
                    </button>
                    {steps.length > 0 && (
                      <ol className="chargen-steps">
                        {steps.map((s, i) => (
                          <li key={i} className="done">{s}</li>
                        ))}
                      </ol>
                    )}
                  </>
                )}
                {error && <p className="error">{error}</p>}
              </div>
            )}

            {step === PROFILE && (createdId || pending) && (
              <ProfileStep
                key={createdId ?? 'pending'}
                ref={profile}
                initial={pending}
                characterId={createdId ?? undefined}
                onWritingChange={setWriting}
              />
            )}
            {step === PROFILE && error && (
              <p className="error">
                {error}{' '}
                {!pending && !createdId && (
                  <button type="button" className="cg-p-text-btn" onClick={() => setRestoring(true)}>
                    Try again
                  </button>
                )}
              </p>
            )}
            {step === PROFILE && !createdId && !pending && (
              <p className="muted">{restoring ? 'Loading the profile…' : 'Generate a character first; its profile opens here.'}</p>
            )}

            {step === GREETINGS && createdId && (
              <GreetingsStep
                ref={greetings}
                characterId={createdId}
                onWritingChange={setWriting}
              />
            )}
            {step === GREETINGS && !createdId && (
              <p className="muted">Generate a character first; its greetings open here.</p>
            )}

            {step === REALISM && createdId && (
              <RealismStep ref={realism} characterId={createdId} onWritingChange={setWriting} />
            )}
            {step === REALISM && !createdId && (
              <p className="muted">Generate a character first; its Porch Life opens here.</p>
            )}

            {step === REVIEW && createdId && (
              <ReviewStep ref={review} characterId={createdId} onWritingChange={setWriting}
                pendingVoice={choice}
                accent={accentEdit?.id === createdId ? accentEdit.value : undefined}
                onAccentChanged={(value) => setAccentEdit({ id: createdId, value,
                  baseline: accentEdit?.id === createdId ? accentEdit.baseline : review.current?.savedAccent() ?? null })}
                conflict={conflict?.id === createdId ? conflict.voice : undefined}
                resolveConflict={resolveConflict}
                onCreatedVoice={async (value) => {
                  const expected = review.current?.savedVoice();
                  if (await pendingVoice.select(value)) {
                    setTakeBaseline(value && expected !== undefined ? { draft: value.draft, expected } : undefined);
                    setConflict(undefined);
                    setError('');
                    return true;
                  }
                  return false;
                }}
                voiceOverride={manual?.voice}
                onVoiceSelected={async (voice, expected) => {
                  if (await pendingVoice.select(null)) {
                    setVoiceOverride({ id: createdId, voice, expected });
                    setTakeBaseline(undefined);
                    setConflict(undefined);
                    setError('');
                  }
                }} />
            )}
            {step === REVIEW && !createdId && (
              <p className="muted">Generate a character first; its review opens here.</p>
            )}
            {step === REVIEW && (pendingVoice.error || error) && <p className="error" role="alert">{pendingVoice.error || error}</p>}
          </div>
        </div>
      </div>

      <nav className="wizard-nav cg-nav" aria-label="Wizard steps">
        {step > 0 && (
          <button
            type="button"
            className="cg-back"
            disabled={savingVoice || pendingVoice.busy || (savedStep ? writing : held)}
            onClick={() => setStep(step - 1)}
          >
            <ArrowLeft />
            Back
          </button>
        )}
        {step === REVIEW ? (
          <button
            type="button"
            ref={finishButton} className="cg-next cg-save-check"
            disabled={held || !createdId}
            onClick={() => void saveAndFinish()}
          >
            <CheckIcon /> Save &amp; Finish
          </button>
        ) : (
          <button
            type="button"
            className="cg-next"
            disabled={!canAdvance || held}
            onClick={() =>
              step === PROFILE
                ? void nextFromProfile()
                : step === GREETINGS
                  ? void toRealism()
                  : setStep(step + 1)
            }
          >
            Next: {STEPS[step + 1]}
            <ArrowRight />
          </button>
        )}
      </nav>
    </div>
  );
}
