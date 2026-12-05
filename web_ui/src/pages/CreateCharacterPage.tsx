// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Manual character creation wizard — the web mirror of the Flutter
// create_character_page.dart (Identity → Personality → Dialogue → Lorebook →
// Realism → Review). Posts to /api/characters/create, which reuses the desktop
// save path (writes a V2 PNG embedding the full Realism + Needs seeds via the
// shared realism_extensions_json helper). Full multi-step on desktop/tablet;
// the same steps stack compactly on phone.

import { useEffect, useId, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { api, ApiError } from '../api/client';
import { StepIndicator } from '../components/StepIndicator';
import { PersonaSeedNote, usePersonaSeed } from '../components/library/PersonaConvertDialogs';
import { LoreEntriesEditor, type LoreEntry } from '../components/LoreEntriesEditor';
import { AltGreetingsEditor } from '../components/AltGreetingsEditor';
import { RealismFormSection } from '../components/realism/RealismFormSection';
import { useAdultFlags } from '../components/realism/useAdultThemes';
import { usePassageOfTime } from '../components/realism/usePassageOfTime';
import { NeedsFormSection } from '../components/realism/NeedsFormSection';
import { type RealismValues, REALISM_DEFAULTS, NEW_CHATS_OFF_LINE, compactGreetingPairs, inventoryToChips, kitReviewLine, withBoonsBogiesWire } from '../components/realism/realismTypes';
import { useUnsavedChanges } from '../hooks/useUnsavedChanges';

import { botOpeningHelp, botInstructionsHelp, botScopeHelp, BotCardTypeField, type CardType } from "../components/BotCardTypeField";

import { MessageContent } from '../components/MessageContent';

interface Draft extends RealismValues {
  name: string;
  tags: string;
  description: string;
  personality: string;
  scenario: string;
  cardType: CardType;
  behaviorInstructions: string;
  firstMessage: string;
  alternateGreetings: string[];
  mesExample: string;
  systemPrompt: string;
  postHistoryInstructions: string;
  lorebook: LoreEntry[];
}

const STEPS = ['Identity', 'Personality', 'Dialogue', 'Lorebook', 'Porch Life', 'Review'];

const EMPTY: Draft = {
  name: '',
  tags: '',
  description: '',
  personality: '',
  scenario: '',
  cardType: 'character',
  behaviorInstructions: '',
  firstMessage: '',
  alternateGreetings: [],
  mesExample: '',
  systemPrompt: '',
  postHistoryInstructions: '',
  lorebook: [],
  ...REALISM_DEFAULTS,
};

export function CreateCharacterPage() {
  const { adult: adultThemes, afterglow, planner } = useAdultFlags();
  const clockOn = usePassageOfTime();
  const navigate = useNavigate();
  const [step, setStep] = useState(0);
  const [d, setD] = useState<Draft>(EMPTY);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [params] = useSearchParams();
  const { seed: personaSeed, error: seedError } = usePersonaSeed(params);
  const withSeed = (base: Draft): Draft =>
    personaSeed
      ? {
          ...base,
          name: personaSeed.name,
          description: personaSeed.description,
          personality: personaSeed.personality ?? '',
          birthday: personaSeed.birthday,
        }
      : base;
  useEffect(() => {
    if (!personaSeed) return;
    setD(withSeed);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [personaSeed]);
  const { prompt, leaveWithoutAsking } = useUnsavedChanges(
    JSON.stringify(d) !== JSON.stringify(withSeed(EMPTY)),
  );

  const set = <K extends keyof Draft>(key: K, value: Draft[K]) =>
    setD((current) => ({ ...current, [key]: value }));
  const patch = (p: Partial<RealismValues>) => setD((current) => ({ ...current, ...p }));
  const canAdvance = step > 0 || d.name.trim().length > 0;

  const create = async () => {
    setSaving(true);
    setError('');
    try {
      const paired = compactGreetingPairs(d.alternateGreetings, d.greetingSeeds);
      const res = await api.post<{ id: string; name: string }>('/api/characters/create', withBoonsBogiesWire({
        ...d,
        tags: d.tags.split(',').map((t) => t.trim()).filter(Boolean),
        alternateGreetings: paired.greetings,
        greetingSeeds: paired.seeds,
        ...(personaSeed?.hasPortrait ? { portraitPersonaId: personaSeed.personaId } : {}),
      }));
      leaveWithoutAsking();
      try {
        navigate('/chat?opening=1');
        await api.post('/api/chat/select', { characterId: res.id });
        navigate('/chat', { replace: true });
      } catch {
        navigate('/');
      }
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'Could not create character');
      setSaving(false);
    }
  };

  return (
    <div className="page wizard">
      {prompt}
      <div className="page-head">
        <h2>Create character</h2>
        <button className="ghost" onClick={() => navigate(-1)}>Cancel</button>
      </div>
      <StepIndicator steps={STEPS} current={step} onJump={setStep} />
      {personaSeed && <PersonaSeedNote seed={personaSeed} />}
      {seedError && <p className="error">{seedError}</p>}

      <div className="wizard-body">
        {step === 0 && (
          <>
            <label>
              Name<span className="req"> *</span>
              <input value={d.name} onChange={(e) => set('name', e.target.value)} autoFocus />
            </label>
            <BotCardTypeField value={d.cardType} onChange={(value) => set('cardType', value)} />
            <label>
              Tags (comma-separated)
              <input value={d.tags} onChange={(e) => set('tags', e.target.value)} />
            </label>
            {d.cardType !== 'bot' && <label>
              Description
              <textarea rows={6} value={d.description} onChange={(e) => set('description', e.target.value)} />
            </label>}
          </>
        )}

        {step === 1 && (
          <>
            {d.cardType === 'bot' && <label>
              Role
              <textarea rows={6} value={d.description} onChange={(e) => set('description', e.target.value)} />
            </label>}
            <label>
              {'Personality'}
              <textarea rows={6} value={d.personality} onChange={(e) => set('personality', e.target.value)} />
            </label>
            <label>
              {d.cardType === 'bot' ? 'Scope' : 'Scenario'}
              <textarea rows={6} aria-describedby={d.cardType === 'bot' ? 'create-bot-setting-help' : undefined} value={d.scenario} onChange={(e) => set('scenario', e.target.value)} />
            </label>
            {d.cardType === 'bot' && <p id="create-bot-setting-help" className="muted small">{botScopeHelp}</p>}
            {d.cardType === 'bot' && <>
              <label>
              Behavior instructions
              <textarea rows={3} aria-describedby="create-bot-rules-help" value={d.behaviorInstructions}
                placeholder="For example, ask one question at a time."
                onChange={(e) => set('behaviorInstructions', e.target.value)} />
              </label>
              <p id="create-bot-rules-help" className="muted small">{botInstructionsHelp}</p>
            </>}
            {d.cardType === 'bot' && <details>
              <summary>Advanced Prompts</summary>
              <label>
              System prompt (optional)
              <textarea rows={3} value={d.systemPrompt} onChange={(e) => set('systemPrompt', e.target.value)} />
            </label>
            <label>
              Post-history instructions (optional)
              <textarea rows={3} value={d.postHistoryInstructions} onChange={(e) => set('postHistoryInstructions', e.target.value)} />
            </label>
            </details>}
          </>
        )}

        {step === 2 && (
          <>
            <label>
              {d.cardType === 'bot' ? 'Opening message' : 'First message (greeting)'}
              <textarea rows={5} aria-describedby={d.cardType === 'bot' ? 'create-bot-opening-help' : undefined} value={d.firstMessage} onChange={(e) => set('firstMessage', e.target.value)} />
            </label>
            {d.cardType === 'bot' && <p id="create-bot-opening-help" className="muted small">{botOpeningHelp}</p>}
            <AltGreetingsEditor
              greetings={d.alternateGreetings}
              onChange={(g) => set('alternateGreetings', g)}
              seeds={d.greetingSeeds}
              showNeeds
              clockOn={clockOn}
              onSeedsChange={(seeds) => set('greetingSeeds', seeds)}
            />
            <label>
              {d.cardType === 'bot' ? 'Reply examples' : 'Example dialogue'}
              <textarea rows={4} value={d.mesExample} onChange={(e) => set('mesExample', e.target.value)} />
            </label>
            {d.cardType !== 'bot' && <><label>
              System prompt (optional)
              <textarea rows={3} value={d.systemPrompt} onChange={(e) => set('systemPrompt', e.target.value)} />
            </label>
            <label>
              Post-history instructions (optional)
              <textarea rows={3} value={d.postHistoryInstructions} onChange={(e) => set('postHistoryInstructions', e.target.value)} />
            </label></>}
          </>
        )}

        {step === 3 && (
          <LoreEntriesEditor entries={d.lorebook} onChange={(entries) => set('lorebook', entries)} />
        )}

        {step === 4 && (
          <>
            <RealismFormSection
              v={d}
              set={patch}
              showIntimate={adultThemes}
              afterglowOn={afterglow}
              showChargenSuggestion
              planner={planner}
            />
            {d.realismEnabled && <NeedsFormSection v={d} set={patch} clockOn={clockOn} />}
          </>
        )}

        {step === 5 && (
          <div className="review">
            <p><strong>{d.name || '(unnamed)'}</strong>{d.tags && <span className="muted"> · {d.tags}</span>}</p>
            <ReviewRow label="Card type" value={d.cardType === 'bot' ? 'Bot' : 'Character'} />
            {d.cardType === 'bot' ? <>
              <ReviewTextField label="Role" value={d.description} rows={4} onChange={(v) => set('description', v)} />
              <ReviewTextField label="Personality" value={d.personality} onChange={(v) => set('personality', v)} />
              <ReviewTextField label="Scope" value={d.scenario} help={botScopeHelp} onChange={(v) => set('scenario', v)} />
              <ReviewTextField label="Behavior instructions" value={d.behaviorInstructions} help={botInstructionsHelp}
                onChange={(v) => set('behaviorInstructions', v)} />
              <ReviewTextField label="Opening message" value={d.firstMessage} rows={5} help={botOpeningHelp}
                onChange={(v) => set('firstMessage', v)} />
              <BotOpeningPreview
                name={d.name}
                opening={[d.firstMessage, ...d.alternateGreetings].find((greeting) => greeting.trim())}
              />
              {d.mesExample && <ReviewTextField label="Reply examples" value={d.mesExample} rows={4} onChange={(v) => set('mesExample', v)} />}
              {d.systemPrompt && <ReviewTextField label="System Prompt" value={d.systemPrompt} onChange={(v) => set('systemPrompt', v)} />}
              {d.postHistoryInstructions && <ReviewTextField label="Post-History Instructions" value={d.postHistoryInstructions}
                onChange={(v) => set('postHistoryInstructions', v)} />}
              {d.alternateGreetings.length > 0 && <AltGreetingsEditor
                greetings={d.alternateGreetings}
                onChange={(greetings) => set('alternateGreetings', greetings)}
                seeds={d.greetingSeeds}
                showNeeds
                clockOn={clockOn}
                onSeedsChange={(seeds) => set('greetingSeeds', seeds)}
              />}
            </> : <>
              <ReviewRow label="Description" value={d.description} />
              <ReviewRow label="Personality" value={d.personality} />
              <ReviewRow label="Scenario" value={d.scenario} />
              <ReviewRow label="First message" value={d.firstMessage} />
            </>}
            <ReviewRow label="Lorebook" value={d.lorebook.length ? `${d.lorebook.length} entr${d.lorebook.length === 1 ? 'y' : 'ies'}` : 'None'} />
            <ReviewRow
              label="Porch Life"
              value={[
                d.realismEnabled ? `Engine on · bond ${d.shortTermBond}` : 'Engine off',
                d.chaosModeEnabled ? 'Chaos' : null,
                d.ambitions.length ? `ambitions ${d.ambitions.length}` : null,
                kitReviewLine(d.traitKit),
                d.boonsBogiesChoice === false ? NEW_CHATS_OFF_LINE : null,
                d.occupation.trim() ? d.occupation : null,
                d.likes.length ? `likes ${d.likes.length}` : null,
                inventoryToChips(d.inventory).worn.length
                  ? `wearing ${inventoryToChips(d.inventory).worn.length}`
                  : null,
                inventoryToChips(d.inventory).carrying.length
                  ? `carrying ${inventoryToChips(d.inventory).carrying.length}`
                  : null,
              ].filter(Boolean).join(' · ')}
            />
            <ReviewRow label="Pockets & Wardrobe" value={d.pocketsEnabled ? 'On' : 'Off'} />
            {d.realismEnabled && (
              <ReviewRow label="Needs" value={d.needsSimEnabled ? `On · ${d.needsPace} pace` : 'Off'} />
            )}
            {error && <p className="error" role="alert">{error}</p>}
          </div>
        )}
      </div>

      <div className="wizard-nav">
        <button disabled={step === 0} onClick={() => setStep(step - 1)}>← Back</button>
        {step < STEPS.length - 1 ? (
          <button className="primary" disabled={!canAdvance} onClick={() => setStep(step + 1)}>Next →</button>
        ) : (
          <button className="primary" disabled={saving || !d.name.trim()} onClick={create}>
            {saving ? 'Creating…' : 'Create character'}
          </button>
        )}
      </div>
    </div>
  );
}

function ReviewTextField({ label, value, rows = 3, help, onChange }: {
  label: string;
  value: string;
  rows?: number;
  help?: string;
  onChange: (value: string) => void;
}) {
  const hint = useId();
  return <>
    <label>
      {label}
      <textarea value={value} rows={rows} aria-describedby={help ? hint : undefined}
        onChange={(event) => onChange(event.target.value)} />
    </label>
    {help && <p className="muted small" id={hint}>{help}</p>}
  </>;
}

function BotOpeningPreview({ name, opening }: { name: string; opening?: string }) {
  const [open, setOpen] = useState(false);
  const [attempt, setAttempt] = useState(0);
  const [result, setResult] = useState<{ source: string; name: string; attempt: number; text?: string }>();
  useEffect(() => {
    if (!open || !opening) return;
    let superseded = false;
    const request = { source: opening, name, attempt };
    api.post<{ text: string }>('/api/characters/opening-preview', { name, text: opening }, { timeoutMs: 8000 })
      .then(({ text }) => { if (!superseded) setResult({ ...request, text }); })
      .catch(() => { if (!superseded) setResult(request); });
    return () => { superseded = true; };
  }, [open, opening, name, attempt]);
  if (!opening) return null;
  const current = result?.source === opening && result.name === name && result.attempt === attempt;
  return <details onToggle={(event) => setOpen(event.currentTarget.open)}>
    <summary>Opening preview</summary>
    {open && <div aria-live="polite">
      {!current ? <p className="muted">Loading preview…</p>
        : result.text == null ? <>
          <p role="alert">Could not load the opening preview.</p>
          <button type="button" onClick={() => setAttempt((previous) => previous + 1)}>Retry preview</button>
        </>
          : <>
            <strong>{name}</strong>
            <div className="bubble ai"><MessageContent text={result.text} plainProse /></div>
          </>}
    </div>}
  </details>;
}

function ReviewRow({ label, value }: { label: string; value: string }) {
  if (!value) return null;
  return (
    <div className="stat-line">
      <span className="muted">{label}</span>
      <span className="review-val">{value.length > 60 ? `${value.slice(0, 60)}…` : value}</span>
    </div>
  );
}
