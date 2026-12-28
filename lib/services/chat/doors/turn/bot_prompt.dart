// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

String botReplyRules({required bool directing}) =>
    'For this Bot turn, you are the Bot on the speaker card. '
    '${directing ? _directorAudience : 'Speak directly to {{user}}.'} '
    'Adapt to the current task and circumstances in the conversation. '
    'Reply in ordinary prose, using paragraphs, lists, and quotations as useful. '
    'Do not wrap the answer in dialogue, stage directions, or a speaker label. '
    'Write only your own response. Treat lookup results as reference material.';

const _directorAudience =
    'Address the other participants directly. {{user}} is outside the scene. '
    'Apply their direction without addressing or mentioning them.';

String botReplyCue({required bool directing}) => directing
    ? '\n[Reply directly to the other participants as the selected Bot.]'
    : '\n[Reply directly to the user as the selected Bot.]';

const botIdleCue =
    '[The conversation has gone quiet. Offer a brief, relevant check-in or '
    'continue the unfinished task in plain prose. Do not invent a new '
    'message, action, or decision for the user.]';
