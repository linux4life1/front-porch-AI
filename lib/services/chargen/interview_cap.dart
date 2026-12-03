// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

const kInterviewTranscriptCap = 16000;

String capInterview(String transcript) =>
    transcript.length > kInterviewTranscriptCap ? '${transcript.substring(0, kInterviewTranscriptCap)}...' : transcript;
