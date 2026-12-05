// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, test } from 'vitest'
import { splitStreamingReasoning } from './reasoningMarkers'

test('separates repeated, mixed-case and unfinished thought spans from live prose', () => {
  expect(splitStreamingReasoning('The bell rings. <THINK>First</THINK>Footsteps. <thi')).toEqual({
    prose: 'The bell rings. Footsteps. ',
    thinking: 'First',
  })
  expect(splitStreamingReasoning('The bell rings. <THINK>First</THINK>Footsteps. <think>Second')).toEqual({
    prose: 'The bell rings. Footsteps. ',
    thinking: 'First\nSecond',
  })
  expect(splitStreamingReasoning('The bell rings. <THINK>First</THINK>Footsteps. <think>Second</think>Lights dim.')).toEqual({
    prose: 'The bell rings. Footsteps. Lights dim.',
    thinking: 'First\nSecond',
  })
})
