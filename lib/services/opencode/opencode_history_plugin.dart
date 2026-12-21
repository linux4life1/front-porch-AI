// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

// Only transform history supplied to the model. Leave the current tool loop,
// signed reasoning and the stored OpenCode transcript intact.
String waifuHistoryPlugin({required bool preserveThinking}) =>
    '''
export default {
  id: "waifu-history",
  server: async () => ({
    "shell.env": async (_, { env }) => {
      // The managed server's bootstrap setting must not block project npm commands.
      env.npm_config_offline = process.env.FPAI_PROJECT_NPM_OFFLINE ?? "false"
    },
    "experimental.chat.messages.transform": async (_, { messages }) => {
      let remaining = ${preserveThinking ? 4096 : 0}
      let past = false
      for (let i = messages.length - 1; i >= 0; i--) {
        const message = messages[i]
        if (message.info.role === "user") past = true
        if (!past || message.info.role !== "assistant") continue
        message.parts = message.parts.filter(part => {
          if (part.type !== "reasoning") return true
          if (!remaining) return false
          const text = part.text || ""
          if (text.length > remaining && part.metadata) return false
          if (text.length > remaining) part.text = text.slice(0, remaining)
          remaining -= (part.text || "").length
          return true
        })
      }
    },
    "experimental.session.compacting": async (_, output) => {
      output.context.push("Carry forward project decisions and their reasons, user preferences, unfinished work and the last verified checks. Distinguish plans from completed edits. Omit secrets and private reasoning.")
    },
  }),
}
''';
