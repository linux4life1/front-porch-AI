// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Edit an existing character — the web mirror of the Flutter character editor.
// Round-trips the core text fields, tags, alternate greetings, the full
// lorebook (enabled + sticky depth), linked worlds, and the Realism Engine +
// Needs Simulation seeds (via /detail's `realism` block ↔ the shared
// realism_extensions_json helper). Posts to /api/characters/<id>.
//
// At /groups/<groupId>/members/<memberId>/edit it is the same editor on a
// group member's own copy (docs/design/group-editor.md): it edits the
// group's copy through /api/groups/<groupId>/members/<memberId>, adds a
// notice and an "In <group>" section, and greys out what the group owns
// (Time & Day, Chaos Mode, Realism Verification, the Worlds tab). A 1:1
// editor says when its character is also in groups.

import { CastButton, type VoiceCast } from '../components/CastVoices';
import { useCharacterVoices, type VoiceStatus } from '../components/voiceMedia/useCharacterVoices';
import { CreateVoiceButton } from '../components/voiceMedia/CreateVoice';
import { VoiceConflict } from '../components/voiceMedia/VoiceConflict';
import { usePendingVoice } from '../components/voiceMedia/voiceCreationApi';
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { useLocation, useNavigate, useParams } from 'react-router-dom';
import { api, ApiError } from '../api/client';
import { AltGreetingsEditor } from '../components/AltGreetingsEditor';
import {
  botInstructionsHelp, botNewChatHelp, botOpeningHelp, botScopeHelp,
} from '../components/BotCardTypeField';
import { TagsField } from '../components/TagsField';
import { CharacterStatsCard } from '../components/CharacterStatsCard';
import { scenarioGroupScopeHelp, scenarioNewChatHelp, scenarioOpeningHelp, scenarioRulesHelp, scenarioSettingHelp, ScenarioCardTypeField, type CardType } from "../components/ScenarioCardTypeField";
import { ExpandableTextField } from '../components/ExpandableTextField';
import { LoreEntriesEditor, type LoreEntry } from '../components/LoreEntriesEditor';
import { IdentitySections, RealismFormSection } from '../components/realism/RealismFormSection';
import { useAdultFlags } from '../components/realism/useAdultThemes';
import { usePassageOfTime } from '../components/realism/usePassageOfTime';
import { NeedsFormSection } from '../components/realism/NeedsFormSection';
import { EditorTabs, type EditorTab } from '../components/EditorTabs';
import { GroupMemberSection, type GroupValues, parseGroupValues } from '../components/GroupMemberSection';
import { TokenBadge } from '../components/realism/controls';
import { type RealismValues, compactGreetingPairs, realismFromDetail, withBoonsBogiesWire } from '../components/realism/realismTypes';
import { useUnsavedChanges } from '../hooks/useUnsavedChanges';
import { type TreeWorld } from './worlds/locations';
import { CharacterWorldsSection } from '../components/groupSetting/CharacterWorldsSection';
import { NO_WORLD, type WorldChoice } from '../components/groupSetting/groupWorldChoice';

interface RawLore {
  name?: string;
  key?: string;
  content?: string;
  enabled?: boolean;
  constant?: boolean;
  stickyDepth?: number;
  /** The entry's whole stored JSON; sent back untouched on save so what
   *  the editor does not show (imported fields, the creator's fingerprint
   *  that tells its own entries from hand-edited ones) survives. */
  ext?: unknown;
}
/** The Title field's placeholder and help line; the desktop editor shows the
 *  same two strings (lib/models/character/card_title.dart). */
const CARD_TITLE_HINT = 'Optional: a full name, or what the card is about';
const CARD_TITLE_HELP = 'Shown under the name in your library. Chats still use the name.';

import { ZonosVoiceImport } from '../components/ZonosVoiceImport';
import { accentConflict, ZonosAccentFields, type ZonosAccent } from '../components/ZonosAccentFields';

interface CharDetail {
  id: string;
  name: string;
  /** Library label beside the name (additive; absent from an older app). */
  title?: string;
  description: string;
  personality: string;
  scenario: string;
  cardType?: CardType;
  keepBot?: boolean;
  keepScenario?: boolean;
  behaviorInstructions?: string;
  facilitationRules?: string;
  firstMessage: string;
  mesExample: string;
  systemPrompt: string;
  postHistoryInstructions: string;
  tags: string[];
  alternateGreetings: string[];
  worldNames: string[];
  /** Where new chats meet (additive; absent from an older app). */
  worlds?: { settingId: string | null; loreIds: string[]; legacyWorldCount?: number };
  lorebook?: { entries: RawLore[] } | null;
  realism?: Partial<RealismValues> | null;
  voiceCast?: VoiceCast;
  ttsVoice?: string | null;
  zonosAccent?: ZonosAccent | null;
  /** The member editor's group (its detail only). */
  groupName?: string;
  /** The group's shared scene, greyed in a member's Time & Day. */
  scene?: { timeOfDay?: string; dayCount?: number; storyStartDate?: string | null; storyStartTime?: string | null };
  /** The other members, for "how they start out feeling about the others". */
  others?: { id: string; name: string }[];
  /** The group's values for the member (the store Edit group shows). */
  groupValues?: unknown;
  /** A 1:1 editor: the groups the character is also in. */
  inGroups?: string[];
  /** A lite member: Realism, Needs and Afterglow start at promotion. */
  lite?: boolean;
  /** False while Porch Life does not let Realism run (absent: allowed). */
  realismAllowed?: boolean;
}

const FIELDS: { key: keyof CharDetail; label: string; rows: number }[] = [
  { key: 'description', label: 'Description', rows: 5 },
  { key: 'personality', label: 'Personality', rows: 3 },
  { key: 'scenario', label: 'Scenario', rows: 3 },
  { key: 'firstMessage', label: 'Opening Message', rows: 4 },
  { key: 'mesExample', label: 'Example Conversations', rows: 4 },
  { key: 'systemPrompt', label: 'System Prompt', rows: 3 },
  { key: 'postHistoryInstructions', label: 'Post-History Instructions', rows: 3 },
];

const botLabels: Partial<Record<keyof CharDetail, string>> = {
  description: 'Role',
  scenario: 'Scope', firstMessage: 'Opening message', mesExample: 'Reply examples',
};
const scenarioLabels: Partial<Record<keyof CharDetail, string>> = {
  description: 'Scene notes', personality: 'Narration style',
  scenario: 'Setting', firstMessage: 'Opening message', mesExample: 'Reply examples',
};

function cardLabel(type: CardType, key: keyof CharDetail) {
  const overrides = type === 'scenario' ? scenarioLabels : type === 'bot' ? botLabels : undefined;
  return overrides?.[key] ?? FIELDS.find((field) => field.key === key)!.label;
}

function conversionHelp(from: CardType, to: CardType) {
  if (from === 'unsupported' || to === 'unsupported') return '';
  if (from === to) {
    if (from === 'scenario') return scenarioNewChatHelp;
    if (from === 'bot') return botNewChatHelp;
    return 'Choose Bot or Scenario to convert this card for new chats. You can switch back here.';
  }
  const names = { character: 'Character', bot: 'Bot', scenario: 'Scenario' };
  const shared = ['description', 'personality', 'scenario'] as const;
  const changes = shared.flatMap((key) => {
    const before = cardLabel(from, key);
    const after = cardLabel(to, key);
    return before === after ? [] : [`${before} → ${after}`];
  });
  return <>Save to convert {names[from]} to {names[to]} for new chats. Your text stays in place.<br />{changes.join(' · ')}</>;
}

// A voice decision authorizes only that voice. Send unrelated fields only
// when edited, keeping each compound field together for the card patcher.
function changedCardFields(detail: CharDetail, before: Record<string, unknown>, now: Record<string, unknown>) {
  const keys = new Set(Object.keys(now).filter((key) => JSON.stringify(now[key]) !== JSON.stringify(before[key])));
  for (const group of [['alternateGreetings', 'greetingSeeds'], ['cardType', 'keepInactiveRules', 'behaviorInstructions', 'facilitationRules', 'voiceCast']]) {
    if (group.some((key) => keys.has(key))) group.forEach((key) => keys.add(key));
  }
  const source: Record<string, unknown> = { ...detail.realism, ...detail };
  const expectedFields = Object.fromEntries([...keys].map((key) => [key, source[key] ?? null]));
  // A greeting or a macro it expands can invalidate a correction made
  // concurrently. Send the original cast for comparison without rewriting it.
  if (detail.cardType === 'scenario') expectedFields.voiceCast = detail.voiceCast ?? null;
  return { ...Object.fromEntries([...keys].map((key) => [key, now[key]])), expectedFields };
}

export function CharacterEditPage() {
  const params = useParams<{ id: string; groupId: string; memberId: string }>();
  const target = params.groupId !== undefined && params.memberId !== undefined
    ? `member:${params.groupId}:${params.memberId}`
    : `character:${params.id}`;
  // Changing targets tears down the old editor and releases its voice draft.
  return <CharacterEditor key={target} params={params} voiceTarget={target} />;
}

function CharacterEditor({ params, voiceTarget }: {
  params: { id?: string; groupId?: string; memberId?: string };
  voiceTarget: string;
}) {
  const { adult: adultThemes, afterglow, planner } = useAdultFlags();
  const clockOn = usePassageOfTime();
  const member = params.groupId !== undefined && params.memberId !== undefined;
  const id = member ? params.memberId : params.id;
  const base = member
    ? `/api/groups/${params.groupId}/members/${params.memberId}`
    : `/api/characters/${params.id}`;
  const navigate = useNavigate();
  const location = useLocation();
  const leave = () => {
    if (location.key === 'default') navigate(member ? `/groups/${params.groupId}/edit` : '/');
    else navigate(-1);
  };
  const [c, setC] = useState<CharDetail | null>(null);
  const [originalType, setOriginalType] = useState<CardType>('character');
  const [title, setTitle] = useState('');
  const [tags, setTags] = useState<string[]>([]);
  const [greetings, setGreetings] = useState<string[]>([]);
  const [lore, setLore] = useState<LoreEntry[]>([]);
  const [rv, setRv] = useState<RealismValues | null>(null);
  const [worldChoice, setWorldChoice] = useState<WorldChoice>(NO_WORLD);
  const [allWorlds, setAllWorlds] = useState<TreeWorld[]>([]);
  const [ttsVoice, setTtsVoice] = useState('');
  const pendingVoice = usePendingVoice(voiceTarget);
  const [fieldConflict, setFieldConflict] = useState<{ key: keyof CharDetail; saved: string | string[] }>();
  const [conflict, setConflict] = useState<string>();
  const saveButton = useRef<HTMLButtonElement>(null);
  const [accent, setAccent] = useState<ZonosAccent | null | undefined>();
  const [tab, setTab] = useState<EditorTab>('Details');
  const [gv, setGv] = useState<GroupValues | null>(null);
  const [gvAsLoaded, setGvAsLoaded] = useState('null');
  const { voiceStatus, setVoiceStatus, retryVoices, voiceNotice } = useCharacterVoices(base);
  const [saving, setSaving] = useState(false);
  const savingNow = useRef(false);
  const editorMounted = useRef(false);
  useLayoutEffect(() => {
    editorMounted.current = true;
    return () => { editorMounted.current = false; };
  }, []);
  const [error, setError] = useState('');
  const opened = useRef<CharDetail | null>(null);
  // Clearing a staged take must not bring back an old full-card snapshot.
  const guardedEdit = useRef(false);
  useLayoutEffect(() => {
    if (pendingVoice.pending || (c && (c.ttsVoice ?? '') !== ttsVoice)) guardedEdit.current = true;
  }, [pendingVoice.pending, c, ttsVoice]);
  const initialFields = useRef<Record<string, unknown> | null>(null);
  const formFields = useMemo(() => {
    if (!c || !rv) return null;
    const paired = compactGreetingPairs(greetings, rv.greetingSeeds);
    return {
      name: c.name,
      ...(member ? {} : { title: (c.title ?? '').trim() }),
      description: c.description,
      personality: c.personality,
      scenario: c.scenario,
      ...(c.cardType && c.cardType !== 'unsupported' ? {
        cardType: c.cardType,
        ...(c.cardType === 'scenario' && c.voiceCast ? { voiceCast: c.voiceCast } : {}),
        keepInactiveRules: true,
        behaviorInstructions: c.cardType === 'bot' || c.keepBot ? c.behaviorInstructions ?? '' : '',
        facilitationRules: c.cardType === 'scenario' || c.keepScenario ? c.facilitationRules ?? '' : '',
      } : {}),
      firstMessage: c.firstMessage,
      mesExample: c.mesExample,
      systemPrompt: c.systemPrompt,
      postHistoryInstructions: c.postHistoryInstructions,
      tags,
      alternateGreetings: paired.greetings,
      ...(c.worlds ? { worlds: worldChoice } : {}),
      lorebook: lore.filter((e) => e.key.trim() || e.content.trim()),
      ...withBoonsBogiesWire(rv),
      greetingSeeds: paired.seeds,
    };
  }, [c, member, tags, greetings, rv, worldChoice, lore]);
  useLayoutEffect(() => {
    initialFields.current ??= formFields;
  }, [formFields]);
  const [loaded, setLoaded] = useState<string | null>(null);
  const editable =
    c && rv ? JSON.stringify({ c, tags, greetings, lore, rv, worldChoice, ttsVoice, accent, gv }) : null;
  useEffect(() => {
    if (loaded === null && editable !== null) setLoaded(editable);
  }, [loaded, editable]);
  const { prompt, leaveWithoutAsking } = useUnsavedChanges(
    (pendingVoice.pending !== null && !pendingVoice.pending.restored) || (loaded !== null && editable !== loaded),
  );

  useEffect(() => {
    if (!id) return;
    api
      .get<CharDetail>(`${base}/detail`)
      .then((d) => {
        opened.current = d;
        setOriginalType(d.cardType ?? 'character');
        setC({ ...d, keepBot: true, keepScenario: true });
        setTitle(d.name);
        setTags(d.tags ?? []);
        setGreetings(d.alternateGreetings ?? []);
        setWorldChoice({
          settingId: d.worlds?.settingId ?? null,
          loreIds: d.worlds?.loreIds ?? [],
        });
        setTtsVoice(d.ttsVoice ?? '');
        setAccent(undefined);
        const g = parseGroupValues(d.groupValues);
        setGv(g);
        setGvAsLoaded(JSON.stringify(g));
        setRv(realismFromDetail(d.realism));
        setLore(
          (d.lorebook?.entries ?? []).map((e) => ({
            name: e.name ?? '',
            key: e.key ?? '',
            content: e.content ?? '',
            enabled: e.enabled ?? true,
            constant: e.constant ?? false,
            stickyDepth: e.stickyDepth ?? 1,
            ...(e.ext !== undefined ? { ext: e.ext } : {}),
          })),
        );
      })
      .catch((e) => setError(e instanceof Error ? e.message : 'Failed to load'));
    api
      .get<{ worlds: TreeWorld[] }>('/api/worlds')
      .then((r) => setAllWorlds(r.worlds ?? []))
      .catch(() => setAllWorlds([]));
  }, [id, base]);

  const tokenChars = useMemo(() => {
    if (!c) return 0;
    const fieldText =
      c.name.length + FIELDS.reduce((sum, f) => sum + ((c[f.key] as string) ?? '').length, 0);
    const greetingText = greetings.reduce((sum, g) => sum + g.length, 0);
    const rules = c.cardType === 'bot' ? c.behaviorInstructions : c.cardType === 'scenario' ? c.facilitationRules : '';
    const guidanceLength = Array.from((rules ?? '').trim()).slice(0, 2000).join('').length;
    return fieldText + greetingText + guidanceLength;
  }, [c, greetings]);

  if (error && !c) return <div className="page"><p className="error" role="alert">{error}</p></div>;
  if (!c || !rv) return <div className="centered"><div className="spinner" /></div>;

  const keepOption = (key: 'keepBot' | 'keepScenario', label: string) => (
    <label className="realism-toggle">
      <span className="realism-toggle-text">
        <span>{label}</span>
        <small>{c[key]
          ? 'Included in exports. Used only when you switch back.'
          : 'Saving will remove these instructions from the card.'}</small>
      </span>
      <input type="checkbox" checked={c[key]}
        onChange={(event) => setC({ ...c, [key]: event.target.checked })} />
    </label>
  );
  const setField = (key: keyof CharDetail, value: string) => setC({ ...c, [key]: value });
  const hiddenNote = !member
    ? undefined
    : c.lite
      ? `${c.name}'s Realism, Needs and Afterglow start when they are promoted to a full member of this group.`
      : c.realismAllowed === false
        ? `Realism, Needs and Afterglow are hidden: the Realism Engine is off in Porch Life. ${c.name}'s settings are kept.`
        : undefined;
  const gvMoved = member && gv !== null && JSON.stringify(gv) !== gvAsLoaded;
  const patch = (p: Partial<RealismValues>) => setRv({ ...rv, ...p });

  const voiceLabel = (key: string) => key ? voiceStatus?.characterVoices?.find((v) => v.id === key)?.name ?? key : 'Global voice';
  const resolveConflict = async (reapply: boolean | null) => {
    if (conflict === undefined) return;
    setConflict(undefined);
    try {
      if (reapply === null || (!reapply && !await pendingVoice.select(null))) return;
      guardedEdit.current = true;
      setC((cur) => cur && { ...cur, ttsVoice: conflict });
      if (!reapply || pendingVoice.pending) setTtsVoice(conflict);
    } finally {
      requestAnimationFrame(() => saveButton.current?.focus());
    }
  };

  const resolveField = (reapply: boolean | null) => {
    if (!fieldConflict) return;
    const { key, saved } = fieldConflict;
    setFieldConflict(undefined);
    if (reapply !== null && opened.current && initialFields.current) {
      guardedEdit.current = true;
      opened.current = { ...opened.current, [key]: saved };
      initialFields.current = { ...initialFields.current, [key]: saved };
      if (!reapply) {
        if (Array.isArray(saved)) setTags(saved);
        else setField(key, saved);
      }
    }
    requestAnimationFrame(() => saveButton.current?.focus());
  };

  const save = async () => {
    if (savingNow.current || pendingVoice.isChanging()) return;
    savingNow.current = true;
    setSaving(true);
    setError('');
    try {
      const changingVoice = pendingVoice.pending !== null || ttsVoice !== (c.ttsVoice ?? '');
      const before = initialFields.current;
      const scenarioEdit = c.cardType === 'scenario' || opened.current?.cardType === 'scenario';
      const fields = before && opened.current && (changingVoice || guardedEdit.current || accent !== undefined || scenarioEdit)
        ? changedCardFields(opened.current, before, { ...formFields, ...(gvMoved ? {groupValues: gv} : {}) })
        : formFields;
      await api.post(base, {
        ...fields,
        ...(pendingVoice.pending
          ? { voiceCreation: pendingVoice.pending, expectedVoice: c.ttsVoice ?? '' }
          : changingVoice ? { ttsVoice, expectedVoice: c.ttsVoice ?? '' } : {}),
        ...(accent !== undefined ? { zonosAccent: accent, expectedAccent: c.zonosAccent ?? null } : {}),
        ...(gvMoved ? { groupValues: gv } : {}),
      });
      if (!editorMounted.current) return;
      void pendingVoice.select(null, true);
      setLoaded(editable);
      leaveWithoutAsking();
      leave();
    } catch (e) {
      if (!editorMounted.current) return;
      const field = e instanceof ApiError ? e.payload.conflictField : null;
      const fresh = field || pendingVoice.pending || accent !== undefined || ttsVoice !== (c.ttsVoice ?? '')
        ? await api.get<CharDetail>(`${base}/detail`).catch(() => null) : null;
      if (!editorMounted.current) return;
      const key = typeof field === 'string' ? field as keyof CharDetail : null;
      if (fresh && key && (key === 'name' || key === 'title' || FIELDS.some((f) => f.key === key))) {
        setFieldConflict({ key, saved: String(fresh[key] ?? '') });
      } else if (fresh && key === 'tags') {
        setFieldConflict({ key, saved: fresh.tags ?? [] });
      } else if (fresh && accent !== undefined && accentConflict(c.zonosAccent, accent, fresh.zonosAccent)) {
        guardedEdit.current = true;
        setC({ ...c, zonosAccent: fresh.zonosAccent });
        setAccent(undefined);
        setError('The saved accent changed. Review it, then choose your accent again.');
      } else if (fresh && (pendingVoice.pending || ttsVoice !== (c.ttsVoice ?? '')) && (fresh.ttsVoice ?? '') !== (c.ttsVoice ?? '')) setConflict(fresh.ttsVoice ?? '');
      else setError(e instanceof ApiError ? e.message : 'Could not save');
      savingNow.current = false;
      setSaving(false);
    }
  };

  const memberTabLocks: Partial<Record<EditorTab, string>> = member
    ? { Worlds: 'Worlds are set per group, not per character.' }
    : {};
  const TIME_DAY_LOCK = 'Time & Day is set per group, not per character.';
  const VERIFICATION_LOCK = 'Realism Verification is set per group, not per character.';

  const importLore = async () => {
    try {
      const list = await api.get<{ id: string; name: string }[]>('/api/characters?scope=allCharacters');
      const others = (list ?? []).filter((x) => x.id !== id);
      if (!others.length) {
        setError('No other characters to import lore from.');
        return;
      }
      const pick = window.prompt(
        `Import lore from which character?\n${others.map((x) => x.name).join(', ')}`,
        others[0]?.name ?? '',
      );
      if (!pick?.trim()) return;
      const match =
        others.find((x) => x.name.toLowerCase() === pick.trim().toLowerCase()) ??
        others.find((x) => x.name.toLowerCase().includes(pick.trim().toLowerCase()));
      if (!match) {
        setError(`No character named "${pick}".`);
        return;
      }
      const d = await api.get<CharDetail>(`/api/characters/${match.id}/detail`);
      const incoming = (d.lorebook?.entries ?? []).map((e) => ({
        name: e.name ?? '',
        key: e.key ?? '',
        content: e.content ?? '',
        enabled: e.enabled ?? true,
        constant: e.constant ?? false,
        stickyDepth: e.stickyDepth ?? 1,
      }));
      if (!incoming.length) {
        setError(`${match.name} has no lorebook entries.`);
        return;
      }
      setLore((prev) => [...prev, ...incoming]);
      setError('');
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Import failed');
    }
  };

  const field = (key: keyof CharDetail) => {
    const f = FIELDS.find((x) => x.key === key)!;
    const label = cardLabel(c.cardType ?? 'character', key);
    const helpText = key === 'scenario'
      ? (c.cardType === 'bot' ? botScopeHelp : c.cardType === 'scenario' ? scenarioSettingHelp : undefined)
      : key === 'firstMessage'
        ? (c.cardType === 'bot' ? botOpeningHelp : c.cardType === 'scenario' ? scenarioOpeningHelp : undefined)
        : undefined;
    return (
      <ExpandableTextField
        label={label}
        ariaLabel={label}
        describedBy={c.cardType === 'bot' || c.cardType === 'scenario' ? {
          scenario: `edit-${c.cardType}-setting-help`,
          firstMessage: `edit-${c.cardType}-opening-help`,
        }[key as 'scenario' | 'firstMessage'] : undefined}
        helpText={helpText}
        rows={f.rows}
        value={(c[f.key] as string) ?? ''}
        onChange={(val) => setField(f.key, val)}
        highlighted
      />
    );
  };

  return (
    <div className="page" ref={(node) => { if (node) node.inert = saving || pendingVoice.busy; }}>
      {prompt}
      {fieldConflict && <VoiceConflict field={FIELDS.find((f) => f.key === fieldConflict.key)?.label.toLowerCase() ?? fieldConflict.key}
        saved={fieldConflict.saved} choice={fieldConflict.key === 'tags' ? tags : String(c[fieldConflict.key] ?? '')}
        resolve={resolveField} />}
      {conflict !== undefined && <VoiceConflict saved={voiceLabel(conflict)} choice={pendingVoice.pending?.name ?? voiceLabel(ttsVoice)}
        resolve={resolveConflict} />}
      <div className="page-head editor-head">
        <h2>Edit {title || c.name}</h2>
        <div className="row-actions">
          <TokenBadge chars={tokenChars} />
          <button className="ghost" disabled={saving || pendingVoice.busy} onClick={leave}>Cancel</button>
          <button className="primary" ref={saveButton} onClick={save} disabled={saving || pendingVoice.busy}
            aria-busy={saving}
            aria-describedby={error ? 'character-save-error' : undefined}>
            {saving ? 'Saving…' : 'Save'}
          </button>
        </div>
      </div>
      {error && <p className="error" role="alert" id="character-save-error">{error}</p>}
      <EditorTabs tab={tab} onTab={setTab} locked={memberTabLocks} />

      {tab === 'Details' && (
        <>
          {member ? (
            <div className="group-notice" data-testid="group-member-notice">
              <span aria-hidden>👥</span>
              <p>
                <strong>
                  You&apos;re editing {c.name} in {c.groupName} only.
                </strong>
                <br />
                This group keeps its own copy of {c.name}. Changes here don&apos;t affect your solo
                chats with {c.name}, and edits to {c.name}&apos;s own card don&apos;t reach this group.
              </p>
            </div>
          ) : (
            (c.inGroups ?? []).length > 0 && (
              <div className="group-notice" data-testid="character-in-groups-note">
                <span aria-hidden>👥</span>
                <p>
                  {c.name} is also in {joinNames(c.inGroups ?? [])}. Groups keep their own copy; changes
                  here don&apos;t reach them.
                </p>
              </div>
            )
          )}
          <div className="editor-avatar" data-testid="editor-avatar">
            <img
              src={
                member
                  ? `/api/groups/${params.groupId}/members/${params.memberId}/avatar`
                  : `/api/characters/${c.id}/avatar`
              }
              alt=""
              width={160}
              height={160}
              onError={(e) => ((e.target as HTMLImageElement).style.visibility = 'hidden')}
            />
          </div>
          {!member && <CharacterStatsCard characterId={c.id} />}

          <h3 className="section-label">Identity</h3>
          <label>
            <span>Name</span>
            <input value={c.name} onChange={(e) => setField('name', e.target.value)} />
          </label>
          <ScenarioCardTypeField value={c.cardType ?? 'character'}
            onChange={(value) => setField('cardType', value)} />
          {originalType !== 'unsupported' && <>
            <p className="muted small" aria-live="polite">{conversionHelp(originalType, c.cardType ?? 'character')}</p>
            {c.cardType !== 'bot' && c.behaviorInstructions?.trim() && keepOption('keepBot', 'Keep Bot instructions')}
            {c.cardType !== 'scenario' && c.facilitationRules?.trim() && keepOption('keepScenario', 'Keep Scenario rules')}
          </>}
          {member && <p className="muted small">{scenarioGroupScopeHelp}</p>}
          {!member && (
            <>
              <label>
                <span>Title</span>
                <input
                  value={c.title ?? ''}
                  placeholder={CARD_TITLE_HINT}
                  onChange={(e) => setField('title', e.target.value)}
                />
              </label>
              <p className="muted small">{CARD_TITLE_HELP}</p>
            </>
          )}
          <TagsField tags={tags} onChange={setTags} />

          {/* A character voice OVERRIDES the global Settings voice, and one can
              arrive without the user picking it (imported cards carry tts_voice).
              Desktop parity: visible AND clearable here. */}
          <h3 className="section-label">Voice</h3>
          {pendingVoice.error && <p role="alert">{pendingVoice.error}</p>}
          {voiceNotice}
          {!pendingVoice.pending && voiceStatus && (
            <>
              <select
                className="voice-select"
                aria-label="Text-to-speech voice"
                value={ttsVoice}
                onChange={async (e) => { const voice = e.target.value; if (await pendingVoice.select(null)) setTtsVoice(voice); }}
              >
                <option value="">
                  Use the global voice
                  {voiceStatus.globalVoice
                    ? ` (${(voiceStatus.characterVoices ?? []).find((v) => v.id === voiceStatus.globalVoice)?.name ?? voiceStatus.globalVoice})`
                    : ' (none picked yet)'}
                </option>
                {ttsVoice && !(voiceStatus.characterVoices ?? []).some((v) => v.id === ttsVoice) && (
                  <option value={ttsVoice}>{ttsVoice.startsWith('zonos-ref-') ? 'Unavailable local voice' : ttsVoice + ' — not available on this engine'}</option>
                )}
                {(voiceStatus.characterVoices ?? []).map((v) => (
                  <option key={v.id} value={v.id}>
                    {v.gender === 'Male' ? '♂ ' : v.gender === 'Female' ? '♀ ' : '⚬ '}
                    {v.name}
                  </option>
                ))}
              </select>
              {!ttsVoice.startsWith('zonos-ref-') && <p className="muted small">
                {ttsVoice && !voiceStatus.characterVoices?.some((v) => v.id === ttsVoice)
                  ? 'Choose a voice on this engine or use the global voice.'
                  : ttsVoice
                  ? 'This character speaks in their own voice — the Settings voice does not apply to them. Choose “Use the global voice” to follow Settings again.'
                  : 'Following the voice set in text-to-speech settings.'}
              </p>}
            </>
          )}

          {!pendingVoice.pending && voiceStatus?.ttsEnabled && voiceStatus.ttsEngine === 'zonos3' && voiceStatus.zonosPackPresent && voiceStatus.canImportVoice &&
            <ZonosVoiceImport<VoiceStatus> onImport={async (id, status) => {
              if (await pendingVoice.select(null)) setTtsVoice(id);
              setVoiceStatus(status);
            }} />}
          <CreateVoiceButton voiceStatus={voiceStatus} previous={ttsVoice} previousLabel={voiceLabel(ttsVoice)}
            refresh={retryVoices} target={voiceTarget} accent={accent === undefined ? c.zonosAccent ?? null : accent}
            pending={pendingVoice.pending} onChange={pendingVoice.select}
            characterName={c.name} roleSuffix={member ? (c.groupName ? ' in ' + c.groupName : '') : c.cardType === 'scenario' ? ' (Scenario facilitator)' : ''} />
          {(voiceStatus?.zonosSupported || c.zonosAccent || accent || pendingVoice.pending) &&
            <ZonosAccentFields value={accent === undefined ? c.zonosAccent ?? null : accent} onChange={setAccent} voiceKey={ttsVoice} pendingVoice={pendingVoice.pending}
              steeringReady={voiceStatus?.zonosSteeringReady}
              previewAvailable={voiceStatus?.ttsEnabled && voiceStatus.ttsEngine === 'zonos3' && voiceStatus.zonosPackPresent} />}

          {c.cardType === 'scenario' && <CastButton card={c} accent={accent === undefined ? c.zonosAccent : accent} value={c.voiceCast} narrator={ttsVoice} text={c.firstMessage}
            onChange={(voiceCast) => setC((cur) => cur && { ...cur, voiceCast })} />}
          <h3 className="section-label">Personality &amp; World</h3>
          {field('description')}
          {field('personality')}
          {field('scenario')}
          {c.cardType === 'bot' && <>
            <p id="edit-bot-setting-help" className="muted small">{botScopeHelp}</p>
            <label>
              Behavior instructions
              <textarea rows={3} aria-describedby="edit-bot-rules-help" value={c.behaviorInstructions ?? ''}
                placeholder="For example, ask one question at a time."
                onChange={(event) => setField('behaviorInstructions', event.target.value)} />
            </label>
            <p id="edit-bot-rules-help" className="muted small">{botInstructionsHelp}</p>
          </>}
          {c.cardType === 'scenario' && <>
            <p id="edit-scenario-setting-help" className="muted small">{scenarioSettingHelp}</p>
            <label>
              Facilitation rules
              <textarea rows={3} aria-describedby="edit-scenario-rules-help" value={c.facilitationRules ?? ''}
                placeholder="How to run the scene..."
                onChange={(event) => setField('facilitationRules', event.target.value)} />
            </label>
            <p id="edit-scenario-rules-help" className="muted small">{scenarioRulesHelp}</p>
          </>}

          <details className="editor-section">
            <summary>Advanced Prompts</summary>
            {field('systemPrompt')}
            {field('postHistoryInstructions')}
          </details>

          {/* Ambitions … Intimate preferences, then the Realism Engine block, as
              the desktop editor lays them out. */}
          <IdentitySections v={rv} set={patch} showIntimate={adultThemes} planner={planner} />
          <RealismFormSection
            v={rv}
            set={patch}
            showIntimate={adultThemes}
            afterglowOn={afterglow}
            showIdentity={false}
            disclaimer="These settings only affect new conversations with this character — your existing chats won't be changed. No cheating with the relationship values!"
            hiddenNote={hiddenNote}
            scene={
              member && c.scene
                ? {
                    timeOfDay: c.scene.timeOfDay ?? rv.timeOfDay,
                    dayCount: c.scene.dayCount ?? rv.dayCount,
                    storyStartDate: c.scene.storyStartDate ?? null,
                    storyStartTime: c.scene.storyStartTime ?? null,
                  }
                : undefined
            }
            lockTimeDay={member ? TIME_DAY_LOCK : undefined}
            lockVerification={member ? VERIFICATION_LOCK : undefined}
            startsAway={
              member
                ? {
                    name: c.name,
                    value: rv.startsAway,
                    onChange: (b) => patch({ startsAway: b }),
                  }
                : undefined
            }
            needs={<NeedsFormSection v={rv} set={patch} clockOn={clockOn} />}
          />

          {member && gv && (
            <GroupMemberSection
              groupName={c.groupName ?? 'the group'}
              memberName={c.name}
              others={c.others ?? []}
              values={gv}
              onChange={setGv}
            />
          )}
        </>
      )}

      {tab === 'Dialogue' && (
        <>
          <h3 className="section-label">{(c.cardType === 'scenario' || c.cardType === 'bot') ? 'Opening message' : 'First Message'}</h3>
          {field('firstMessage')}
          {c.cardType === 'scenario' && <p id="edit-scenario-opening-help" className="muted small">{scenarioOpeningHelp}</p>}
          {c.cardType === 'bot' && <p id="edit-bot-opening-help" className="muted small">{botOpeningHelp}</p>}
          <AltGreetingsEditor
            showOpeningState={c.cardType !== 'scenario'}
            editorCopy
            greetings={greetings}
            onChange={setGreetings}
            seeds={rv.greetingSeeds}
            showNeeds
            clockOn={clockOn}
            onSeedsChange={(seeds) => patch({ greetingSeeds: seeds })}
          />
          <h3 className="section-label">{(c.cardType === 'scenario' || c.cardType === 'bot') ? 'Reply examples' : 'Example Dialogue'}</h3>
          {field('mesExample')}
        </>
      )}

      {tab === 'Lorebook' && (
        <>
          <h3 className="section-label">Lorebook</h3>
          <p className="muted small">World lore entries inject context when keywords are detected.</p>
          <LoreEntriesEditor
            entries={lore}
            onChange={setLore}
            editorChrome={{ onFromCharacter: importLore, fileName: `${(c.name || 'lorebook').replace(/[^a-zA-Z0-9_-]+/g, '_')}_lorebook.json` }}
          />
        </>
      )}

      {tab === 'Worlds' && !member && (
        <CharacterWorldsSection
          name={c.name}
          value={worldChoice}
          onChange={setWorldChoice}
          worlds={allWorlds}
          legacyWorldCount={c.worlds?.legacyWorldCount ?? 0}
        />
      )}

    </div>
  );
}

/** "The Porch Trio and Book Club", as a sentence lists names. */
export function joinNames(names: string[]): string {
  if (names.length <= 1) return names[0] ?? '';
  if (names.length === 2) return `${names[0]} and ${names[1]}`;
  return `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;
}
