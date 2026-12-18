// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Manual character creation wizard — the web mirror of the Flutter
// create_character_page.dart (Identity → Personality → Dialogue → Lorebook →
// Realism → Review). Posts to /api/characters/create, which reuses the desktop
// save path (writes a V2 PNG embedding the full Realism + Needs seeds via the
// shared realism_extensions_json helper). Full multi-step on desktop/tablet;
// the same steps stack compactly on phone.

import { CreateVoiceButton } from '../components/voiceMedia/CreateVoice';
import { usePendingVoice } from '../components/voiceMedia/voiceCreationApi';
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

import { ZonosVoiceImport } from '../components/ZonosVoiceImport';
import { ZonosAccentFields, type ZonosAccent } from '../components/ZonosAccentFields';
import { botOpeningHelp, botInstructionsHelp, botScopeHelp } from "../components/BotCardTypeField";

import { MessageContent } from '../components/MessageContent';
import { scenarioOpeningHelp, scenarioRulesHelp, scenarioSettingHelp, ScenarioCardTypeField, type CardType } from "../components/ScenarioCardTypeField";

interface Draft extends RealismValues {
  name: string;
  tags: string;
  description: string;
  personality: string;
  scenario: string;
  cardType: CardType;
  behaviorInstructions: string;
  ttsVoice: string;
  zonosAccent: ZonosAccent | null;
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
  behaviorInstructions: '',
  ttsVoice: '',
  zonosAccent: null,
  facilitationRules: 'Narrate the setting and incidental characters. Leave the player’s actions and dialogue to them.',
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
  const pendingVoice = usePendingVoice('create');
  const [adoptedTake, setAdoptedTake] = useState<string | null>(null);
  const recovery = pendingVoice.pending?.restored && adoptedTake !== pendingVoice.pending.take ? pendingVoice.pending : null;
  const voiceForSave = recovery ? null : pendingVoice.pending;
  const selectExistingVoice = async (voice: string) => {
    if (voiceForSave === null || await pendingVoice.select(null)) set('ttsVoice', voice);
  };
  const [voiceStatus, setVoiceStatus] = useState<{ canImportVoice?: boolean; zonosSupported?: boolean; zonosPackPresent?: boolean; zonosSteeringReady?: boolean; ttsEnabled?: boolean; ttsEngine?: string; characterVoices?: { id: string; name: string }[] } | null>(null);
  const [voiceAttempt, setVoiceAttempt] = useState(0);
  const [voiceFailed, setVoiceFailed] = useState(false);
  const retryVoices = () => { setVoiceFailed(false); setVoiceAttempt((n) => n + 1); };
  useEffect(() => {
    let active = true;
    api.get<typeof voiceStatus>('/api/voice/status').then((status) => {
      if (active) setVoiceStatus(status);
    }).catch(() => { if (active) setVoiceFailed(true); });
    return () => { active = false; };
  }, [voiceAttempt]);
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
    voiceForSave !== null || JSON.stringify(d) !== JSON.stringify(withSeed(EMPTY)),
  );

  const set = <K extends keyof Draft>(key: K, value: Draft[K]) =>
    setD((current) => ({ ...current, [key]: value }));
  const patch = (p: Partial<RealismValues>) => setD((current) => ({ ...current, ...p }));
  const canAdvance = step > 0 || d.name.trim().length > 0;

  const held = saving || pendingVoice.busy;
  const create = async () => {
    if (held || pendingVoice.isChanging()) return;
    setSaving(true);
    setError('');
    try {
      const paired = compactGreetingPairs(d.alternateGreetings, d.greetingSeeds);
      const res = await api.post<{ id: string; name: string }>('/api/characters/create', withBoonsBogiesWire({
        ...d,
        ...(voiceForSave ? { voiceCreation: voiceForSave } : d.ttsVoice.startsWith('zonos-ref-') ? { expectedVoice: '' } : {}),
        tags: d.tags.split(',').map((t) => t.trim()).filter(Boolean),
        alternateGreetings: paired.greetings,
        greetingSeeds: paired.seeds,
        ...(personaSeed?.hasPortrait ? { portraitPersonaId: personaSeed.personaId } : {}),
      }));
      if (voiceForSave) void pendingVoice.select(null, true);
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
        <button className="ghost" disabled={held} onClick={() => navigate(-1)}>Cancel</button>
      </div>
      <StepIndicator steps={STEPS} current={step} onJump={held ? undefined : setStep} />
      {personaSeed && <PersonaSeedNote seed={personaSeed} />}
      {seedError && <p className="error">{seedError}</p>}

      <div className="wizard-body" ref={(node) => { if (node) node.inert = held; }}>
        {step === 0 && (
          <>
            <label>
              Name<span className="req"> *</span>
              <input value={d.name} onChange={(e) => set('name', e.target.value)} autoFocus />
            </label>
            <ScenarioCardTypeField value={d.cardType} onChange={(value) => set('cardType', value)} />
            {voiceFailed && <p role="alert">Could not load saved voices. <button type="button" onClick={retryVoices}>Retry</button></p>}
            {voiceStatus && !voiceForSave && <>
              <label>
                Text-to-speech voice
                <select className="voice-select" value={d.ttsVoice} onChange={(event) => void selectExistingVoice(event.target.value)}>
                  <option value="">Use the global voice</option>
                  {d.ttsVoice && !voiceStatus.characterVoices?.some((voice) => voice.id === d.ttsVoice) &&
                    <option value={d.ttsVoice}>{d.ttsVoice.startsWith('zonos-ref-') ? 'Unavailable local voice' : 'Voice unavailable on this engine'}</option>}
                  {voiceStatus.characterVoices?.map((voice) => <option key={voice.id} value={voice.id}>{voice.name}</option>)}
                </select>
              </label>
              {voiceStatus.ttsEnabled && voiceStatus.ttsEngine === 'zonos3' && voiceStatus.zonosPackPresent && voiceStatus.canImportVoice &&
                <ZonosVoiceImport<NonNullable<typeof voiceStatus>> onImport={async (id, status) => {
                  await selectExistingVoice(id);
                  setVoiceStatus(status);
                }} />}
            </>}
              {pendingVoice.error && <p role="alert">{pendingVoice.error}</p>}
              <CreateVoiceButton characterName={d.name} roleSuffix={d.cardType === 'scenario' ? ' (Scenario facilitator)' : ''} previous={d.ttsVoice}
                previousLabel={voiceStatus?.characterVoices?.find((v) => v.id === d.ttsVoice)?.name} refresh={retryVoices} target="create"  accent={d.zonosAccent} pending={pendingVoice.pending} onChange={pendingVoice.select}
                onUseRecovered={recovery ? () => setAdoptedTake(recovery.take) : undefined} saveAction="Create character" />
              {(voiceStatus?.zonosSupported || d.zonosAccent || voiceForSave) && <ZonosAccentFields value={d.zonosAccent} onChange={(value) => set('zonosAccent', value)} voiceKey={d.ttsVoice} pendingVoice={voiceForSave}
                steeringReady={voiceStatus?.zonosSteeringReady}
                previewAvailable={voiceStatus?.ttsEnabled && voiceStatus.ttsEngine === 'zonos3' && voiceStatus.zonosPackPresent} />}
            <label>
              Tags (comma-separated)
              <input value={d.tags} onChange={(e) => set('tags', e.target.value)} />
            </label>
            {d.cardType !== 'bot' && d.cardType !== 'scenario' && <label>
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
            ) : d.cardType === 'bot' ? (
              <>
                <ScenarioWritingField label="Role" value={d.description} onChange={(text) => set('description', text)} />
                <ScenarioWritingField label="Personality" value={d.personality} onChange={(text) => set('personality', text)} />
                <ScenarioWritingField label="Scope" value={d.scenario} help={botScopeHelp} onChange={(text) => set('scenario', text)} />
                <ScenarioWritingField label="Behavior instructions" value={d.behaviorInstructions} help={botInstructionsHelp} onChange={(text) => set('behaviorInstructions', text)} />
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
            {(d.cardType === 'scenario' || d.cardType === 'bot') && <details>
              <summary>Advanced Prompts (optional)</summary>
              <ScenarioWritingField label="System Prompt" value={d.systemPrompt} onChange={(text) => set('systemPrompt', text)} />
              <ScenarioWritingField label="Post-History Instructions" value={d.postHistoryInstructions} onChange={(text) => set('postHistoryInstructions', text)} />
            </details>}
          </>
        )}

        {step === 2 && (
          <>
            {(d.cardType === 'scenario' || d.cardType === 'bot') ? (
              <ScenarioWritingField label="Opening message" value={d.firstMessage} rows={5} help={d.cardType === 'bot' ? botOpeningHelp : scenarioOpeningHelp} onChange={(text) => set('firstMessage', text)} />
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
            {(d.cardType === 'scenario' || d.cardType === 'bot') ? (
              <ScenarioWritingField label="Reply examples" value={d.mesExample} rows={4} onChange={(text) => set('mesExample', text)} />
            ) : (
              <label>
                Example dialogue
                <textarea rows={4} value={d.mesExample} onChange={(e) => set('mesExample', e.target.value)} />
              </label>
            )}
            {d.cardType !== 'scenario' && d.cardType !== 'bot' && <><label>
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
            <ReviewRow label="Card type" value={{ bot: 'Bot', scenario: 'Scenario', character: 'Character', unsupported: 'Unsupported' }[d.cardType]} />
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
              <AltGreetingsEditor
                greetings={d.alternateGreetings}
                onChange={(greetings) => set('alternateGreetings', greetings)}
                seeds={d.greetingSeeds}
                showNeeds
                clockOn={clockOn}
                onSeedsChange={(seeds) => set('greetingSeeds', seeds)}
              />
            </> : d.cardType === 'scenario' ? (
              <>
                <ReviewTextField label="Scene notes" value={d.description} onChange={(text) => set('description', text)} />
                <ReviewTextField label="Narration style" value={d.personality} onChange={(text) => set('personality', text)} />
                <ReviewTextField label="Setting" value={d.scenario} help={scenarioSettingHelp} onChange={(text) => set('scenario', text)} />
                <ReviewTextField label="Facilitation rules" value={d.facilitationRules} help={scenarioRulesHelp} onChange={(text) => set('facilitationRules', text)} />
                <ReviewTextField label="Opening message" value={d.firstMessage} help={scenarioOpeningHelp} onChange={(text) => set('firstMessage', text)} />
                <ReviewTextField label="Reply examples" value={d.mesExample} onChange={(text) => set('mesExample', text)} />
                <ReviewTextField label="System Prompt" value={d.systemPrompt} onChange={(text) => set('systemPrompt', text)} />
                <ReviewTextField label="Post-History Instructions" value={d.postHistoryInstructions} onChange={(text) => set('postHistoryInstructions', text)} />
                {d.alternateGreetings.map((greeting, index) => (
                  <ReviewTextField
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
            {voiceForSave && <ReviewRow label="Voice" value={voiceForSave.name + ' · Pending save'} />}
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
        <button disabled={held || step === 0} onClick={() => setStep(step - 1)}>← Back</button>
        {step < STEPS.length - 1 ? (
          <button className="primary" disabled={held || !canAdvance} onClick={() => setStep(step + 1)}>Next →</button>
        ) : (
          <button className="primary" disabled={held || !d.name.trim()} onClick={create}>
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
      <MacroField label={label} ariaLabel={label} expandLabel={`Expand ${label}`} value={value} rows={rows}
        describedBy={help ? helpId : undefined} onChange={onChange} />
      {help && <p id={helpId} className="muted small">{help}</p>}
    </>
  );
}
