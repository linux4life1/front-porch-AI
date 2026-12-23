// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/services/chat/chat_readable_export.dart';
import 'package:front_porch_ai/services/chat/generation_metadata.dart';

ChatMessage _ai(String text, Map<String, dynamic> generation) {
  return ChatMessage(
    text: text,
    sender: 'Misty',
    isUser: false,
    metadata: {kGenerationMeta: generation},
  );
}

void main() {
  final exportedAt = DateTime.utc(2026, 12, 23, 4, 15);
  final first = {
    'backend': 'KoboldCpp',
    'backend_version': '1.122.1',
    'model_name': 'Misty RP',
    'model_filename': 'misty-rp-Q6_K.gguf',
    'quantization': 'Q6_K',
    'sha256':
        'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    'context_size': 16384,
    'kv_cache': 'f16',
    'swa': false,
    'sampling': {'temperature': 0.8, 'top_p': 0.9},
  };
  final second = {
    'backend': 'OpenRouter',
    'model_name': 'other/model',
    'model_filename': 'model',
    'context_size': 8192,
    'sampling': {'temperature': 1.0},
  };

  ChatReadableExportInput input({
    List<ChatMessage>? messages,
    Map<String, dynamic>? live,
  }) {
    return ChatReadableExportInput(
      messages:
          messages ??
          [
            ChatMessage(
              text: 'Hello <script>alert(1)</script>',
              sender: 'Alex',
              isUser: true,
            ),
            _ai('Hi there', first),
            ChatMessage(text: 'Keep going', sender: 'Alex', isUser: true),
            _ai('Switched reply', second),
          ],
      characterName: 'Misty',
      userName: 'Alex',
      exportedAt: exportedAt,
      sessionStartedAt: DateTime.utc(2026, 12, 22, 18, 0),
      characterVersion: '1.2',
      characterId: 'misty-card',
      systemPrompt: 'Stay in character. <b>no html</b>',
      liveGeneration: live,
      platformLabel: 'Desktop/Linux',
      frontendVersion: '1.0.0',
    );
  }

  test('plain text export includes Configuration Info, omitted remote fields, and a switch note', () {
    final text = encodeChatPlainText(input());
    expect(text, contains('=== Configuration Info ==='));
    expect(text, contains('Frontend: Front Porch AI 1.0.0 (Desktop/Linux)'));
    expect(text, contains('Backend: KoboldCpp 1.122.1'));
    expect(text, contains('Model: Misty RP (misty-rp-Q6_K.gguf)'));
    expect(text, contains('Quantization: Q6_K'));
    expect(
      text,
      contains(
        'SHA256: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      ),
    );
    expect(text, isNot(contains('Header Fingerprint:')));
    expect(text, contains('SWA: Off'));
    expect(text, contains('KV Cache: f16'));
    expect(text, contains('Context: 16,384'));
    expect(text, contains('Character Card: Misty · 1.2 · misty-card'));
    expect(text, contains('System Prompt:'));
    expect(text, contains('Stay in character. <b>no html</b>'));
    expect(
      text,
      contains('Switched to other/model (model), Context 8,192 at message 4'),
    );
    expect(text, contains('Alex: Hello <script>alert(1)</script>'));
    expect(text, contains('Misty: Hi there'));
  });

  test(
    'plain text uses Header Fingerprint label and never calls it SHA256',
    () {
      final finger = {
        'backend': 'KoboldCpp',
        'model_filename': 'local.gguf',
        'header_fingerprint':
            'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      };
      final text = encodeChatPlainText(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            _ai('Hello', finger),
          ],
        ),
      );
      expect(
        text,
        contains(
          'Header Fingerprint: cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
        ),
      );
      expect(text, isNot(contains('SHA256:')));
    },
  );

  test('HTML export escapes message, prompt, and metadata and uses collapsible sections', () {
    final html = encodeChatHtml(input());
    expect(
      html,
      contains('<details class="config"><summary>Configuration Info</summary>'),
    );
    expect(
      html,
      contains('<details class="prompt"><summary>System Prompt</summary>'),
    );
    expect(html, contains('Stay in character. &lt;b&gt;no html&lt;/b&gt;'));
    expect(html, contains('Hello &lt;script&gt;alert(1)&lt;/script&gt;'));
    expect(html, isNot(contains('<script>alert(1)</script>')));
    expect(html, contains('prefers-color-scheme: dark'));
    expect(
      html,
      contains('Switched to other/model (model), Context 8,192 at message 4'),
    );
    expect(
      html,
      contains('<span class="model">Misty RP (misty-rp-Q6_K.gguf)</span>'),
    );
  });

  test(
    'HTML injection in metadata and prompt cannot break out of the document',
    () {
      final evil = {
        'backend': 'KoboldCpp',
        'model_name': '<img src=x onerror=alert(1)>',
        'model_filename': 'x.gguf',
      };
      final html = encodeChatHtml(
        ChatReadableExportInput(
          messages: [
            ChatMessage(
              text: '"><script>steal()</script>',
              sender: 'Alex',
              isUser: true,
            ),
            _ai('ok', evil),
          ],
          characterName: 'Misty',
          userName: 'Alex',
          exportedAt: exportedAt,
          systemPrompt: '</pre><script>evil()</script>',
        ),
      );
      expect(html, isNot(contains('<script>steal()</script>')));
      expect(html, isNot(contains('<script>evil()</script>')));
      expect(html, isNot(contains('<img src=x onerror=alert(1)>')));
      expect(html, contains('&lt;img src=x onerror=alert(1)&gt;'));
      expect(htmlEscape('<a href="x">'), '&lt;a href=&quot;x&quot;&gt;');
    },
  );

  test('remote live fallback omits hash, quant, SWA, and KV when those fields are absent', () {
    final live = {
      'backend': 'OpenRouter',
      'model_name': 'remote-model',
      'context_size': 8192,
      'sampling': {'temperature': 0.7},
    };
    final text = encodeChatPlainText(
      input(
        messages: [
          ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
          ChatMessage(text: 'Hello', sender: 'Misty', isUser: false),
        ],
        live: live,
      ),
    );
    expect(text, contains('Backend: OpenRouter'));
    expect(text, contains('Model: remote-model'));
    expect(text, isNot(contains('SHA256:')));
    expect(text, isNot(contains('Header Fingerprint:')));
    expect(text, isNot(contains('Quantization:')));
    expect(text, isNot(contains('SWA:')));
    expect(text, isNot(contains('KV Cache:')));
    expect(text, isNot(contains('Backend: OpenRouter 1.')));
  });

  test(
    'modelSwitchNotes reports the message number where the identity changed',
    () {
      final notes = modelSwitchNotes([
        ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
        _ai('one', first),
        ChatMessage(text: 'again', sender: 'Alex', isUser: true),
        _ai('two', second),
      ]);
      expect(notes, [
        'Switched to other/model (model), Context 8,192 at message 4',
      ]);
      expect(notes, hasLength(1));
    },
  );

  ChatMessage regenReply({
    required List<String> swipes,
    required int swipeIndex,
    required List<Map<String, dynamic>> generations,
  }) {
    return ChatMessage(
      text: swipes[swipeIndex],
      sender: 'Misty',
      isUser: false,
      swipes: swipes,
      swipeIndex: swipeIndex,
      swipeMetadata: [
        for (final gen in generations) {kGenerationMeta: gen},
      ],
    );
  }

  test(
    'Configuration Info follows the active swipe after a regen on model B',
    () {
      final modelA = {
        'backend': 'KoboldCpp',
        'model_name': 'Model A',
        'model_filename': 'a.gguf',
      };
      final modelB = {
        'backend': 'OpenRouter',
        'model_name': 'Model B',
        'model_filename': 'b',
      };
      final text = encodeChatPlainText(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            regenReply(
              swipes: const ['from A', 'from B'],
              swipeIndex: 1,
              generations: [modelA, modelB],
            ),
          ],
        ),
      );
      expect(text, contains('Model: Model B (b)'));
      expect(text, contains('Misty: from B'));
      expect(text, contains('(Model B (b))'));
      expect(text, isNot(contains('Model: Model A (a.gguf)')));
    },
  );

  test('Configuration Info follows swipe-back to model B after regen A then B then C', () {
    final modelA = {'model_name': 'Model A', 'model_filename': 'a.gguf'};
    final modelB = {'model_name': 'Model B', 'model_filename': 'b.gguf'};
    final modelC = {'model_name': 'Model C', 'model_filename': 'c.gguf'};
    final text = encodeChatPlainText(
      input(
        messages: [
          ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
          regenReply(
            swipes: const ['from A', 'from B', 'from C'],
            swipeIndex: 1,
            generations: [modelA, modelB, modelC],
          ),
        ],
      ),
    );
    expect(text, contains('Model: Model B (b.gguf)'));
    expect(text, contains('Misty: from B'));
    expect(text, isNot(contains('Model: Model A (a.gguf)')));
    expect(text, isNot(contains('Model: Model C (c.gguf)')));
  });

  test('unstamped legacy chat labels live fallback as current export-time configuration', () {
    final live = {
      'backend': 'OpenRouter',
      'model_name': 'current-remote',
      'context_size': 4096,
    };
    final text = encodeChatPlainText(
      input(
        messages: [
          ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
          ChatMessage(text: 'Hello', sender: 'Misty', isUser: false),
        ],
        live: live,
      ),
    );
    expect(
      text,
      contains('Current configuration at export (not recorded for this chat)'),
    );
    expect(text, contains('Model: current-remote'));
    expect(text, contains('Misty: Hello'));
  });

  test('wrong-typed generation metadata does not throw during export', () {
    final crafted = ChatMessage(
      text: 'Hello',
      sender: 'Misty',
      isUser: false,
      metadata: {
        kGenerationMeta: {
          'model_name': 12,
          'model_filename': true,
          'backend': ['KoboldCpp'],
          'sha256': 99,
        },
      },
    );
    expect(
      () => encodeChatPlainText(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            crafted,
          ],
        ),
      ),
      returnsNormally,
    );
    expect(
      () => encodeChatHtml(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            crafted,
          ],
        ),
      ),
      returnsNormally,
    );
  });

  test(
    'an impersonated user turn does not swallow the next AI switch note',
    () {
      final text = encodeChatPlainText(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            _ai('one', first),
            ChatMessage(
              text: 'as the bot',
              sender: 'Alex',
              isUser: true,
              metadata: {kGenerationMeta: second},
            ),
            _ai('two', second),
          ],
        ),
      );
      expect(
        text,
        contains(
          '[Switched to other/model (model), Context 8,192 at message 4]',
        ),
      );
      final html = encodeChatHtml(
        input(
          messages: [
            ChatMessage(text: 'Hi', sender: 'Alex', isUser: true),
            _ai('one', first),
            ChatMessage(
              text: 'as the bot',
              sender: 'Alex',
              isUser: true,
              metadata: {kGenerationMeta: second},
            ),
            _ai('two', second),
          ],
        ),
      );
      expect(
        html,
        contains(
          '<p class="switch">Switched to other/model (model), Context 8,192 at message 4</p>',
        ),
      );
    },
  );
}
