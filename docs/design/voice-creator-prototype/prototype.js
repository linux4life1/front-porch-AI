'use strict';

const $ = (id) => document.getElementById(id);
const query = new URLSearchParams(location.search);
const profile = query.get('case') || 'ready';
const editor = query.get('editor') || 'edit';
const deployment = query.get('surface') === 'desktop' ? 'Desktop app' : 'Hosted web';
const context = {
  create: ['Create character', 'Create character'],
  review: ['AI creator review', 'Save & Finish'],
  scenario: ['Edit Scenario facilitator', 'Save character'],
  member: ['Edit Mara · Harbor Group', 'Save member'],
  edit: ['Edit character', 'Save character'],
}[editor] || ['Edit character', 'Save character'];

document.documentElement.dataset.theme = query.get('theme') === 'light' ? 'light' : 'dark';
$('surface').textContent = deployment + ' · Design prototype';
$('editor-heading').textContent = $('editor-path').textContent = context[0];
$('save').textContent = context[1];
$('commit-help').textContent = 'Applies when you select ' + context[1] + '.';

const providers = {
  moss: { name: 'MOSS', size: '6.0 GB', state: 'ready' },
  qwen: { name: 'Qwen', size: '2.8 GB', state: 'ready' },
};
if (profile === 'missing' || profile === 'install-error') providers.moss.state = 'missing';
if (profile === 'unavailable') {
  providers.moss.state = 'unsupported';
  providers.qwen.state = 'unsupported';
}
if (profile === 'qwen-missing') providers.qwen.state = 'missing';
if (profile === 'qwen-only') providers.moss.state = 'memory';
if (profile === 'permission') providers.moss.state = 'permission';

const dialog = $('creator');
const settings = $('model-settings');
const renderer = {
  name: 'ZONOS3', size: '1.1 GiB',
  state: profile === 'renderer-missing' ? 'missing' : profile === 'renderer-owner' ? 'permission' : 'ready',
};
const packs = { ...providers, zonos: renderer };
const audio = $('audio');
const prompt = $('brief');
const radio = (value) => document.querySelector('input[name=provider][value=' + value + ']');
const state = {
  provider: Object.keys(providers).find((id) => providers[id].state === 'ready') || null,
  takes: [], serial: 0, nextVoiceId: 0, selected: 0, operation: 0, playing: 0, playbackTicket: 0, activity: '',
  saved: context[0] === 'Create character' ? 'Use the global voice' : 'Savannah',
  savedId: editor === 'create' ? 'global' : 'savannah',
  pending: '', pendingId: '', generationFailed: false,
  saveFailed: false, conflicted: false, targetId: 'member-01', target: 'Mara O’Neill',
};
const committedVoices = new Map();
const savedByTarget = new Map([[state.targetId, { id: state.savedId, name: state.saved }]]);
paintVoice();
$('review-actions').hidden = editor !== 'review';

const statusLabels = {
  ready: 'Ready', missing: 'Download required', unsupported: 'Unavailable',
  memory: 'Needs memory', permission: 'Owner download', downloading: 'Downloading',
  verifying: 'Verifying', failed: 'Download failed',
};

function modelMessage(model) {
  if (model.state === 'permission') return 'Ask the host owner to download ' + model.name + '.';
  if (model.state === 'memory') return 'This host has too little available memory for MOSS. Try Qwen.';
  if (model.state === 'unsupported') return 'Voice creation is unavailable on this host. You can still choose an existing voice.';
  if (model.state === 'missing') return model.size + ' download required for ' + model.name + '.';
  if (model.state === 'downloading') return 'Downloading ' + model.name + ' model (' + model.progress + '%)…';
  if (model.state === 'verifying') return 'Verifying ' + model.name + ' model files…';
  if (model.state === 'failed') return 'Download interrupted. Retry the ' + model.name + ' download.';
  return model.name + ' model ready';
}

function downloadAction(model) {
  return model.state === 'missing' ? 'Download ' + model.name : model.state === 'failed' ? 'Retry ' + model.name + ' download' : '';
}

function renderDownload(model, status, bar, button, message = modelMessage(model)) {
  const action = downloadAction(model);
  say(status, message, model.state === 'failed');
  $(bar).hidden = !['downloading', 'verifying'].includes(model.state);
  if (model.state === 'downloading') $(bar).value = model.progress;
  else $(bar).removeAttribute('value');
  $(button).hidden = !action;
  if (action) $(button).textContent = action;
}

for (const [id, model] of Object.entries(packs)) {
  const row = document.createElement('article');
  row.className = 'panel model-setting';
  row.innerHTML = '<h4></h4><p role="status" tabindex="-1"></p><progress max="100"></progress><button type="button"></button>';
  const [heading, status, progress, button] = row.children;
  heading.textContent = model.name;
  status.id = id + '-settings-status';
  progress.id = id + '-settings-progress';
  progress.setAttribute('aria-label', model.name + ' model download');
  button.id = id + '-settings-download';
  button.addEventListener('click', () => startDownload(model, status, button));
  $('model-rows').append(row);
}
const fixtureRoot = new URL(query.get('fixtures') || '../../listening-test/', location.href);
const sampleAudio = (provider) => new URL('raw/references/' + provider + '/maeve.wav', fixtureRoot);
const dialogueAudio = (provider) => new URL('raw/zonos3/maeve-' + provider + '-01.wav', fixtureRoot);
const targetContext = { member: 'Harbor Group · Private member', scenario: 'Scenario facilitator' }[editor] || 'Voice design';
$('creator-description').textContent = state.target + ' · ' + targetContext;

function paintVoice() {
  const picker = $('voice');
  for (const option of picker.querySelectorAll('[data-created]')) option.remove();
  const choices = new Map(committedVoices);
  if (state.pendingId) choices.set(state.pendingId, state.pending);
  for (const [id, name] of choices) {
    const matches = [...picker.options].filter((item) => (item.dataset.name || item.textContent) === name).length;
    const description = id === state.pendingId ? 'new take' : matches > 1 ? 'created voice ' + matches : 'created voice';
    const option = new Option(matches ? name + ' (' + description + ')' : name, id);
    option.dataset.created = '';
    option.dataset.name = name;
    picker.add(option);
  }
  picker.value = state.pendingId || state.savedId;
  say('assignment', state.pending ? 'Pending voice · ' + state.pending : '');
}

function clearPending() {
  state.pending = '';
  state.pendingId = '';
}

function focusGeneration() {
  if (!$('generate').disabled) {
    $('generate').focus();
  } else if (state.provider && !radio(state.provider).disabled) {
    radio(state.provider).focus();
  } else {
    prompt.focus();
  }
}

function say(id, message, error = false) {
  $(id).textContent = message;
  $(id).dataset.error = String(error);
}

function selectedTake() {
  return state.takes.find((take) => take.id === state.selected);
}

function refresh() {
  for (const [id, model] of Object.entries(providers)) {
    $(id + '-state').textContent = statusLabels[model.state] + ' · ' + model.size;
    radio(id).checked = id === state.provider;
    radio(id).disabled = model.state === 'unsupported';

  }
  const model = providers[state.provider];
  if (model) {
    renderDownload(model, 'provider-message', 'provider-progress', 'install');
  } else {
    say('provider-message', profile === 'unavailable' ? modelMessage(providers.moss) : 'Choose a model to see how to make it available.');
    $('install').hidden = $('provider-progress').hidden = true;
  }
  for (const [id, pack] of Object.entries(packs)) {
    renderDownload(pack, id + '-settings-status', id + '-settings-progress', id + '-settings-download');
  }
  const bytes = new TextEncoder().encode(prompt.value.normalize('NFC').trim()).length;
  const canGenerate = model?.state === 'ready' && bytes > 0 && bytes <= 1024 && !state.activity;
  $('generate').disabled = !canGenerate;
  $('generate').textContent = state.takes.length ? 'Generate another' : 'Generate sample';
  $('cancel-job').hidden = state.activity !== 'generation';
  $('empty-takes').hidden = state.takes.length > 0;
  $('take-options').hidden = state.takes.length === 0;
  $('playback').hidden = state.takes.length === 0;
  const take = selectedTake();
  const hasSelection = Boolean(take);
  $('sample').disabled = !hasSelection || state.playing !== 0;
  $('dialogue').disabled = !hasSelection || renderer.state !== 'ready' || state.playing !== 0;
  renderDownload(renderer, 'renderer-note', 'renderer-progress', 'install-renderer');
  $('renderer-help').hidden = renderer.state !== 'ready';
  $('renderer-help').textContent = 'Dialogue uses this card’s accent in the app. This prototype plays a fixed fixture.';
  $('stop').hidden = state.playing === 0;
  $('use').disabled = !take?.heard || !$('voice-name').value.trim();
}

function renderTakes() {
  const focusedId = document.activeElement?.dataset.take;
  $('takes').replaceChildren(...state.takes.map((take) => {
    const label = document.createElement('label');
    label.className = 'take';
    const input = document.createElement('input');
    input.type = 'radio';
    input.name = 'take';
    input.dataset.take = take.id;
    input.checked = take.id === state.selected;
    input.addEventListener('change', () => {
      stop(true);
      state.selected = take.id;
      say('playback-status', '');
      refresh();
    });
    const span = document.createElement('span');
    const name = document.createElement('strong');
    name.textContent = 'Take ' + take.id;
    const model = document.createElement('small');
    model.textContent = providers[take.provider].name + (take.heard ? ' · Dialogue previewed' : '');
    span.append(name, model);
    label.append(input, span);
    return label;
  }));
  refresh();
  if (focusedId) {
    const options = [...$('takes').querySelectorAll('input')];
    (options.find((item) => item.dataset.take === focusedId) || options.find((item) => item.checked))?.focus();
  }
}

function stop(moveFocus = false) {
  if (!state.playing) return;
  const focus = moveFocus && document.activeElement === $('stop');
  state.playing = 0;
  audio.pause();
  audio.removeAttribute('src');
  audio.load();
  if (focus && dialog.open) {
    refresh();
    if (!$(state.kind).disabled) $(state.kind).focus();
  }
}

function close() {
  state.operation++;
  state.activity = '';
  stop();
  state.takes = [];
  state.selected = 0;
  state.serial = 0;
  dialog.close();
  $('open').focus();
}

function startPlayback(kind) {
  const take = selectedTake();
  if (!take) return;
  if (profile === 'playback-error' && !take.failed) {
    take.failed = true;
    say('playback-status', 'Couldn’t play this preview. Try again.', true);
    return;
  }
  const active = ++state.playbackTicket;
  state.playing = active;
  state.kind = kind;
  audio.src = kind === 'sample' ? sampleAudio(take.provider) : dialogueAudio(take.provider);
  say('playback-status', kind === 'sample' ? 'Starting sample…' : 'Starting dialogue…');
  refresh();
  $('stop').focus();
  audio.play().then(() => {
    if (state.playing !== active || selectedTake() !== take) return;
    if (kind === 'dialogue') {
      take.heard = true;
      renderTakes();
    }
    say('playback-status', kind === 'sample' ? 'Playing sample.' : 'Playing dialogue.');
  }).catch(() => {
    if (state.playing !== active) return;
    stop(true);
    say('playback-status', 'Couldn’t play this preview. Try again.', true);
    refresh();
  });
}

$('open').addEventListener('click', () => {
  say('generation-status', '');
  say('playback-status', '');
  say('assignment', state.pending ? 'Pending voice · ' + state.pending : '');
  dialog.showModal();
  refresh();
  $('creator-title').focus();
});
$('close').addEventListener('click', close);
$('cancel').addEventListener('click', close);
dialog.addEventListener('cancel', (event) => { event.preventDefault(); close(); });
dialog.addEventListener('keydown', (event) => {
  if (event.key !== 'Tab') return;
  const controls = [...dialog.querySelectorAll('button, input, textarea, summary')].filter((item) =>
    !item.disabled && item.getClientRects().length && (item.type !== 'radio' || item.checked));
  const first = controls.at(0);
  const last = controls.at(-1);
  if (event.shiftKey && (document.activeElement === first || document.activeElement === $('creator-title'))) {
    event.preventDefault();
    last.focus();
  } else if (!event.shiftKey && document.activeElement === last) {
    event.preventDefault();
    first.focus();
  }
});
for (const id of Object.keys(providers)) {
  radio(id).addEventListener('change', () => { state.provider = id; refresh(); });
}
prompt.addEventListener('input', () => {
  const bytes = new TextEncoder().encode(prompt.value.normalize('NFC').trim()).length;
  say('brief-hint', bytes > 1024 ? 'Shorten the description to 1,024 UTF-8 bytes.' : 'Example: Low, clear voice with a measured pace and a little warmth.', bytes > 1024);
  refresh();
});
$('voice-name').addEventListener('input', refresh);
function startDownload(model, focusStatus, button) {
  if (!model || !downloadAction(model)) return;
  model.state = 'downloading';
  model.progress = 16;
  model.starts = (model.starts || 0) + 1;
  refresh();
  focusStatus.focus();
  setTimeout(() => {
    model.progress = 64;
    refresh();
  }, 220);
  setTimeout(() => {
    model.state = 'verifying';
    refresh();
  }, 560);
  setTimeout(() => {
    const failed = profile === 'install-error' && model === providers.moss && model.starts === 1;
    model.state = failed ? 'failed' : 'ready';
    refresh();
    if (document.activeElement !== focusStatus) return;
    if (failed) button.focus();
    else if (dialog.open && model === providers[state.provider]) focusGeneration();
    else if (dialog.open && model === renderer) {
      if ($('dialogue').disabled) focusGeneration();
      else $('dialogue').focus();
    }
  }, 940);
}

$('provider-message').tabIndex = -1;
$('install').addEventListener('click', () => startDownload(providers[state.provider], $('provider-message'), $('install')));
$('install-renderer').addEventListener('click', () => startDownload(renderer, $('renderer-note'), $('install-renderer')));
$('open-model-settings').addEventListener('click', () => {
  settings.showModal();
  $('models-title').focus();
});
$('close-model-settings').addEventListener('click', () => settings.close());
settings.addEventListener('close', () => $('open-model-settings').focus());
$('generate').addEventListener('click', () => {
  const ticket = ++state.operation;
  const target = state.targetId;
  const provider = state.provider;
  state.activity = 'generation';
  say('generation-status', 'Generating on the host…');
  refresh();
  $('cancel-job').focus();
  setTimeout(() => {
    if (ticket !== state.operation || !dialog.open || target !== state.targetId) return;
    const focused = document.activeElement === $('cancel-job');
    state.activity = '';
    if (profile === 'generation-error' && !state.generationFailed && state.takes.length) {
      state.generationFailed = true;
      say('generation-status', 'Generation failed. Your previous take is still available.', true);
    } else {
      const take = { id: ++state.serial, voiceId: 'created-' + ++state.nextVoiceId, provider, heard: false };
      state.takes = [...(state.takes.length === 2 ? state.takes.filter((item) => item.id === state.selected).slice(0, 1) : state.takes), take];
      if (state.takes.length === 1) state.selected = take.id;
      renderTakes();
      say('generation-status', state.takes.length === 1 ? 'Take ready to audition.' : 'New take ready. Choose which take to audition.');
    }
    refresh();
    if (focused) focusGeneration();
  }, profile === 'late' ? 1400 : 750);
});
$('cancel-job').addEventListener('click', () => {
  state.operation++;
  state.activity = '';
  say('generation-status', 'Generation cancelled.');
  refresh();
  focusGeneration();
});
$('sample').addEventListener('click', () => startPlayback('sample'));
$('dialogue').addEventListener('click', () => startPlayback('dialogue'));
$('stop').addEventListener('click', () => {
  stop(true);
  say('playback-status', 'Playback stopped.');
  refresh();
});
audio.addEventListener('ended', () => {
  stop(true);
  say('playback-status', 'Preview finished.');
  refresh();
});

$('use').addEventListener('click', () => {
  state.pending = $('voice-name').value.trim();
  state.pendingId = selectedTake().voiceId;
  paintVoice();
  say('editor-status', 'Voice selected. Select ' + context[1] + ' to apply it.');
  close();
});
$('voice').addEventListener('change', (event) => {
  if (event.target.value === state.pendingId) return;
  const value = event.target.value;
  clearPending();
  paintVoice();
  event.target.value = value;
  say('editor-status', 'Selection changed. Save to apply it.');
});
$('import').addEventListener('click', () => say('editor-status', 'The existing Import WAV reference flow opens here.'));
$('existing-preview').addEventListener('click', () => say('editor-status', 'The existing voice preview opens here.'));
$('accent').addEventListener('change', () => {
  $('strength').hidden = $('strength-label').hidden = $('accent').value === 'off';
});
$('portrait-save').addEventListener('click', () => say('editor-status', 'Portrait saved. Finish the review to apply the pending voice.'));
$('review-back').addEventListener('click', () => {
  $('review-draft').hidden = false;
  $('editor-card').hidden = true;
  $('review-return').focus();
});
$('review-return').addEventListener('click', () => {
  $('review-draft').hidden = true;
  $('editor-card').hidden = false;
  $('open').focus();
});
$('discard').addEventListener('click', () => {
  clearPending();
  $('conflict-actions').hidden = true;
  paintVoice();
  say('editor-status', 'Changes discarded. Saved voice · ' + state.saved);
});
$('save').addEventListener('click', () => {
  if (!$('conflict-actions').hidden) {
    $('reload-choice').focus();
    return;
  }
  if (profile === 'save-error' && state.pending && !state.saveFailed) {
    state.saveFailed = true;
    say('editor-status', 'Save failed. Your selected take is still available. Try Save again.', true);
    return;
  }
  if (profile === 'stale' && state.pending && !state.conflicted) {
    state.conflicted = true;
    state.saved = 'Wyatt';
    state.savedId = 'wyatt';
    savedByTarget.set(state.targetId, { id: state.savedId, name: state.saved });
    say('editor-status', 'The saved voice changed to Wyatt in another editor.', true);
    $('conflict-actions').hidden = false;
    $('reload-choice').focus();
    return;
  }
  const option = $('voice').selectedOptions[0];
  if (state.pendingId) committedVoices.set(state.pendingId, state.pending);
  state.saved = state.pending || option.dataset.name || option.textContent;
  state.savedId = state.pendingId || option.value;
  savedByTarget.set(state.targetId, { id: state.savedId, name: state.saved });
  clearPending();
  paintVoice();
  say('editor-status', 'Saved voice · ' + state.saved);
});
$('reload-choice').addEventListener('click', () => {
  clearPending();
  $('conflict-actions').hidden = true;
  paintVoice();
  say('editor-status', 'Latest saved voice · ' + state.saved);
  $('save').focus();
});
$('reapply').addEventListener('click', () => {
  $('conflict-actions').hidden = true;
  say('editor-status', 'Voice selected. Review the assignment and save again.');
  $('save').focus();
});

// In-memory fixture state is exposed for test assertions. The app owns these values.
window.voicePrototype = {
  state,
  packs,
  savedFor: (targetId) => savedByTarget.get(targetId),
  switchTarget(targetId, name) {
    if (dialog.open) close();
    state.target = name;
    state.targetId = targetId;
    clearPending();
    const saved = savedByTarget.get(targetId) || { id: 'wyatt', name: 'Wyatt' };
    savedByTarget.set(targetId, saved);
    state.saved = saved.name;
    state.savedId = saved.id;
    $('conflict-actions').hidden = true;
    const heading = editor === 'member' ? 'Edit ' + name + ' · Harbor Group' : 'Edit ' + name;
    $('editor-heading').textContent = $('editor-path').textContent = heading;
    $('identity').textContent = name;
    $('creator-description').textContent = name + ' · ' + targetContext;
    $('voice-name').value = name + '’s voice';
    prompt.value = '';
    prompt.dispatchEvent(new Event('input'));
    say('editor-status', '');
    paintVoice();
  },
};
refresh();
if (query.get('open') === '1') $('open').click();
