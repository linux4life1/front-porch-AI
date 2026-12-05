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
import { MacroField } from '../components/MacroField';
import { RealismFormSection } from '../components/realism/RealismFormSection';
import { useAdultFlags } from '../components/realism/useAdultThemes';
import { usePassageOfTime } from '../components/realism/usePassageOfTime';
import { NeedsFormSection } from '../components/realism/NeedsFormSection';
import { type RealismValues, REALISM_DEFAULTS, NEW_CHATS_OFF_LINE, compactGreetingPairs, inventoryToChips, kitReviewLine, withBoonsBogiesWire } from '../components/realism/realismTypes';
import { useUnsavedChanges } from '../hooks/useUnsavedChanges';

import { scenarioOpeningHelp, scenarioRulesHelp, scenarioSettingHelp, ScenarioCardTypeField, type CardType } from "../components/ScenarioCardTypeField";

interface Draft extends RealismValues {
  name: string;
  tags: string;
  description: string;
  personality: string;
  scenario: string;
  cardType: CardType;
  facilitationRules: string;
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
  facilitationRules: '',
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
  // "Make a Character" → Manual: start from a persona.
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
  // A persona's seed is where the page starts, not an edit.
  const { prompt, leaveWithoutAsking } = useUnsavedChanges(
    JSON.stringify(d) !== JSON.stringify(withSeed(EMPTY)),
  );

  const set = <K extends keyof Draft>(key: K, value: Draft[K]) => setD({ ...d, [key]: value });
  const patch = (p: Partial<RealismValues>) => setD({ ...d, ...p });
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
      // Open the new character so creation is verifiable end-to-end.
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
            <ScenarioCardTypeField value={d.cardType} onChange={(value) => set('cardType', value)} />
            <label>
              Tags (comma-separated)
              <input value={d.tags} onChange={(e) => set('tags', e.target.value)} />
            </label>
            {d.cardType !== 'scenario' && <label>
              Description
              <textarea rows={6} value={d.description} onChange={(e) => set('description', e.target.value)} />
            </label>}
          </>
        )}

        {step === 1 && (
          <>
            {d.cardType === 'scenario' ? (
              <>
                <ScenarioWritingField label="Scene notes" value={d.description} onChange={(text) => set('description', text)} />
                <ScenarioWritingField label="Narration style" value={d.personality} onChange={(text) => set('personality', text)} />
                <ScenarioWritingField label="Setting" value={d.scenario} help={scenarioSettingHelp} onChange={(text) => set('scenario', text)} />
                <ScenarioWritingField label="Facilitation rules" value={d.facilitationRules} help={scenarioRulesHelp} onChange={(text) => set('facilitationRules', text)} />
              </>
            ) : (
              <>
                <label>
                  Personality
                  <textarea rows={6} value={d.personality} onChange={(e) => set('personality', e.target.value)} />
                </label>
                <label>
                  Scenario
                  <textarea rows={6} value={d.scenario} onChange={(e) => set('scenario', e.target.value)} />
                </label>
              </>
            )}
            {d.cardType === 'scenario' && <details>
              <summary>Advanced Prompts (optional)</summary>
              <ScenarioWritingField label="System Prompt" value={d.systemPrompt} onChange={(text) => set('systemPrompt', text)} />
              <ScenarioWritingField label="Post-History Instructions" value={d.postHistoryInstructions} onChange={(text) => set('postHistoryInstructions', text)} />
            </details>}
          </>
        )}

        {step === 2 && (
          <>
            {d.cardType === 'scenario' ? (
              <ScenarioWritingField label="Opening message" value={d.firstMessage} rows={5} help={scenarioOpeningHelp} onChange={(text) => set('firstMessage', text)} />
            ) : (
              <label>
                First message (greeting)
                <textarea rows={5} value={d.firstMessage} onChange={(e) => set('firstMessage', e.target.value)} />
              </label>
            )}
            <AltGreetingsEditor
              showOpeningState={d.cardType !== 'scenario'}
              greetings={d.alternateGreetings}
              onChange={(g) => set('alternateGreetings', g)}
              seeds={d.greetingSeeds}
              showNeeds
              clockOn={clockOn}
              onSeedsChange={(seeds) => set('greetingSeeds', seeds)}
            />
            {d.cardType === 'scenario' ? (
              <ScenarioWritingField label="Reply examples" value={d.mesExample} rows={4} onChange={(text) => set('mesExample', text)} />
            ) : (
              <label>
                Example dialogue
                <textarea rows={4} value={d.mesExample} onChange={(e) => set('mesExample', e.target.value)} />
              </label>
            )}
            {d.cardType !== 'scenario' && <><label>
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
            <ReviewRow label="Card type" value={d.cardType === 'scenario' ? 'Scenario' : 'Character'} />
            {d.cardType === 'scenario' ? (
              <>
                <ReviewField label="Scene notes" value={d.description} onChange={(text) => set('description', text)} />
                <ReviewField label="Narration style" value={d.personality} onChange={(text) => set('personality', text)} />
                <ReviewField label="Setting" value={d.scenario} help={scenarioSettingHelp} onChange={(text) => set('scenario', text)} />
                <ReviewField label="Facilitation rules" value={d.facilitationRules} help={scenarioRulesHelp} onChange={(text) => set('facilitationRules', text)} />
                <ReviewField label="Opening message" value={d.firstMessage} help={scenarioOpeningHelp} onChange={(text) => set('firstMessage', text)} />
                <ReviewField label="Reply examples" value={d.mesExample} onChange={(text) => set('mesExample', text)} />
                <ReviewField label="System Prompt" value={d.systemPrompt} onChange={(text) => set('systemPrompt', text)} />
                <ReviewField label="Post-History Instructions" value={d.postHistoryInstructions} onChange={(text) => set('postHistoryInstructions', text)} />
                {d.alternateGreetings.map((greeting, index) => (
                  <ReviewField
                    key={index}
                    label={`Alt Greeting ${index + 1}`}
                    value={greeting}
                    onChange={(text) => set('alternateGreetings', d.alternateGreetings.map((value, at) => at === index ? text : value))}
                  />
                ))}
              </>
            ) : (
              <>
                <ReviewRow label="Description" value={d.description} />
                <ReviewRow label="Personality" value={d.personality} />
                <ReviewRow label="Scenario" value={d.scenario} />
                <ReviewRow label="First message" value={d.firstMessage} />
              </>
            )}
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

function ReviewRow({ label, value }: { label: string; value: string }) {
  if (!value) return null;
  return (
    <div className="stat-line">
      <span className="muted">{label}</span>
      <span className="review-val">{value.length > 60 ? `${value.slice(0, 60)}…` : value}</span>
    </div>
  );
}

function ReviewField({
  label,
  value,
  help,
  onChange,
}: {
  label: string;
  value: string;
  help?: string;
  onChange: (text: string) => void;
}) {
  const helpId = useId();
  return (
    <>
      <label>
        {label}
        <textarea
          rows={3}
          value={value}
          onChange={(event) => onChange(event.target.value)}
          aria-describedby={help ? helpId : undefined}
        />
      </label>
      {help && <p id={helpId} className="muted small">{help}</p>}
    </>
  );
}

function ScenarioWritingField({
  label,
  value,
  help,
  onChange,
  rows,
}: {
  label: string;
  value: string;
  help?: string;
  onChange: (text: string) => void;
  rows?: number;
}) {
  const helpId = useId();
  return (
    <>
      <MacroField label={label} ariaLabel={label} value={value} rows={rows}
        describedBy={help ? helpId : undefined} onChange={onChange} />
      {help && <p id={helpId} className="muted small">{help}</p>}
    </>
  );
}
