// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for ChatMessage - the core data structure for chat history.
// Covers serialization, swipe handling, thinking tag stripping, and metadata.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/chat_message.dart';

/// Helper to build text with thinking tags (tags rendered invisibly in terminal).
String _thinkingText({required String content, bool inProgress = false}) {
  final open = '<think>';
  final close = '</think>';
  if (inProgress) {
    return open + content;
  }
  return open + content + close;
}

void main() {
  group('text and swipes', () {
    test(
      'text reads and writes the active swipe, and an out-of-range index clamps', () {
        final msg = ChatMessage(
          text: 'Swipe 1', sender: 'Luna', isUser: false, swipes: ['Original', 'Swipe 1', 'Swipe 2'], swipeIndex: 1,
        );
        expect(msg.text, 'Swipe 1');

        msg.text = 'New Swipe 1';
        expect(msg.swipes[1], 'New Swipe 1');
        expect(msg.text, 'New Swipe 1');

        // With no swipes the text is the only item.
        final bare = ChatMessage(text: 'Hello', sender: 'Luna', isUser: false);
        expect(bare.text, 'Hello');
        expect(bare.swipes, ['Hello']);

        // An empty swipe list refuses the write rather than throwing.
        final empty = ChatMessage(
          text: '', sender: 'Luna', isUser: false, swipes: [],
        );
        empty.text = 'New text';
        expect(empty.swipes, isEmpty);

        // The constructor clamps, so access never raises a RangeError.
        final clamped = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, swipes: ['Hello'], swipeIndex: 99,
        );
        expect(clamped.swipeIndex, 0);
        expect(clamped.text, 'Hello');
      },
    );
  });

  group('promptText (photo-aware eval/context text)', () {
    test(
      'a photo turn carries the shared-a-photo marker instead of blank text', () {
        expect(
          ChatMessage(text: 'Hello!', sender: 'You', isUser: true).promptText, 'Hello!',
        );

        // The bug: realism evals saw a bare "You: " for a photo-only turn.
        final photoOnly = ChatMessage(
          text: '', sender: 'You', isUser: true, metadata: {'is_user_image': true, 'image_path': '/x/y.png'},
        );
        expect(photoOnly.promptText, '[shared a photo]');

        final withText = ChatMessage(
          text: 'do you like it?', sender: 'You', isUser: true, metadata: {'is_user_image': true, 'image_path': '/x/y.png'},
        );
        expect(withText.promptText, 'do you like it? [shared a photo]');

        // Once captioned the marker carries the description.
        final captioned = ChatMessage(
          text: '', sender: 'You', isUser: true, metadata: {
            'is_user_image': true, 'image_path': '/x/y.png', 'image_caption': 'a sunset over the porch',
          },
        );
        expect(
          captioned.promptText, '[shared a photo: a sunset over the porch]',
        );
      },
    );
  });

  group('toPromptHistoryLine (generation history — think stripped)', () {
    // THE BUG (Nina chat, 2026-08-11): history used raw m.text, so every
    // prior think blocks re-entered the next generation prompt. Rerolls
    // re-executed the previous scene. Guard: line must be think-free and
    // must equal the promptText form evals already use.
    test(
      'a history line is think-free and carries the same markers as promptText', () {
        final closed = ChatMessage(
          text:
              '<think>\nplan the massage scene again\n</think>\n*She settles into the hot tub.*',
          sender: 'Nina', isUser: false,
        );
        final line = closed.toPromptHistoryLine();
        expect(line, 'Nina: *She settles into the hot tub.*');
        expect(line.contains('<think>'), isFalse);
        expect(line.contains('massage scene'), isFalse);

        // An unclosed block (still streaming) is stripped too.
        final streaming = ChatMessage(
          text: '<think>\nstill planning the entryway\n', sender: 'Nina', isUser: false,
        );
        expect(streaming.toPromptHistoryLine(), 'Nina: ');
        expect(streaming.toPromptHistoryLine().contains('<think>'), isFalse);

        final photo = ChatMessage(
          text: '', sender: 'You', isUser: true, metadata: {
            'is_user_image': true, 'image_caption': 'a red kite over the bay',
          },
        );
        expect(
          photo.toPromptHistoryLine(), 'You: [shared a photo: a red kite over the bay]',
        );

        // Director notes stay bracketed rather than reading as character speech.
        final director = ChatMessage(
          text: 'nudge: lean into the quiet', sender: 'Director', isUser: false, characterId: '__director__',
        );
        expect(
          director.toPromptHistoryLine(), '[Director: nudge: lean into the quiet]',
        );

        // An image share with no prose describes its prompt.
        final share = ChatMessage(
          text: '', sender: 'Studio', isUser: false, metadata: {
            'is_generated_image': true, 'image_prompt': 'Nina by a lantern stall',
          },
        );
        expect(
          share.toPromptHistoryLine(), 'Studio: [shares a generated image: Nina by a lantern stall]',
        );
      },
    );
  });

  group('displayText', () {
    test('thinking tags come out and the rest is trimmed', () {
      expect(
        ChatMessage(text: 'Hello!', sender: 'Luna', isUser: false).displayText, 'Hello!',
      );

      expect(
        ChatMessage(
          text:
              _thinkingText(content: 'Let me think about this carefully') + 'Hello!',
          sender: 'Luna', isUser: false,
        ).displayText, 'Hello!',
      );
      expect(
        ChatMessage(
          text: _thinkingText(content: 'partial', inProgress: true), sender: 'Luna', isUser: false,
        ).displayText, '',
      );

      // Several blocks with prose between them keep only the prose.
      expect(
        ChatMessage(
          text:
              _thinkingText(content: 'first') + 'Between' + _thinkingText(content: 'second'),
          sender: 'Luna', isUser: false,
        ).displayText, 'Between',
      );
      expect(
        ChatMessage(
          text: _thinkingText(content: 'reasoning') + 'Hello there!', sender: 'Luna', isUser: false,
        ).displayText, 'Hello there!',
      );

      expect(
        ChatMessage(
          text: '  Hello  \n', sender: 'Luna', isUser: false,
        ).displayText, 'Hello',
      );
      expect(
        ChatMessage(
          text: _thinkingText(content: 'only thinking'), sender: 'Luna', isUser: false,
        ).displayText, '',
      );

      // Tag matching is case-insensitive.
      expect(
        ChatMessage(
          text: '<THINK>upper</THINK>Hello', sender: 'Luna', isUser: false,
        ).displayText, 'Hello',
      );
    });
  });

  group('thinkingContent', () {
    test(
      'the closed block wins, an open one is still read, and none means null', () {
        expect(
          ChatMessage(
            text: 'Hello world', sender: 'Luna', isUser: false,
          ).thinkingContent, isNull,
        );
        expect(
          ChatMessage(
            text: 'texthello', sender: 'Luna', isUser: false,
          ).thinkingContent, isNull,
        );

        expect(
          ChatMessage(
            text:
                _thinkingText(content: 'Let me think about this carefully') + 'Hello!',
            sender: 'Luna', isUser: false,
          ).thinkingContent, 'Let me think about this carefully',
        );
        expect(
          ChatMessage(
            text: _thinkingText(
              content: 'I am still working on this...', inProgress: true,
            ), sender: 'Luna', isUser: false,
          ).thinkingContent, 'I am still working on this...',
        );
        expect(
          ChatMessage(
            text: _thinkingText(content: '  spaced content  '), sender: 'Luna', isUser: false,
          ).thinkingContent, 'spaced content',
        );

        // A closed block takes priority over an open one.
        final both = ChatMessage(
          text:
              _thinkingText(content: 'Closed block') + _thinkingText(content: 'Open block', inProgress: true),
          sender: 'Luna', isUser: false,
        );
        expect(
          both.thinkingContent, 'Closed block', reason: 'completed block takes priority',
        );
      },
    );
  });

  group('hasThinking', () {
    test('a thinking tag or a nonzero duration both count as thinking', () {
      expect(
        ChatMessage(
          text: _thinkingText(content: 'reasoning'), sender: 'Luna', isUser: false,
        ).hasThinking, isTrue,
      );
      expect(
        ChatMessage(text: 'Hello', sender: 'Luna', isUser: false).hasThinking, isFalse,
      );

      final timed = ChatMessage(text: 'Hello', sender: 'Luna', isUser: false);
      timed.thinkingDurationMs = 500;
      expect(timed.hasThinking, isTrue);

      // Zero is not thinking.
      expect(
        ChatMessage(text: 'Hello', sender: 'Luna', isUser: false).hasThinking, isFalse,
      );
    });
  });

  group('metadata', () {
    test(
      'the active swipe metadata wins, falling back to the message metadata', () {
        expect(
          ChatMessage(
            text: 'Hello', sender: 'Luna', isUser: false, metadata: {'key': 'value'},
          ).activeMetadata, {'key': 'value'},
        );

        final atSwipe = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, swipes: ['Hello', 'Hello2'], swipeMetadata: [
            null, {'swipeKey': 'swipeValue'},
          ], swipeIndex: 1,
        );
        expect(atSwipe.activeMetadata, {'swipeKey': 'swipeValue'});

        // A null swipe entry falls back to the message metadata.
        final nullSwipe = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, metadata: {'fallback': true}, swipeMetadata: [null, null], swipeIndex: 1,
        );
        expect(nullSwipe.activeMetadata, {'fallback': true});

        // Writing creates the entry, padding with nulls when the index is beyond the list.
        final created = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false,
        );
        created.activeMetadata = {'new': 'data'};
        expect(created.swipeMetadata.length, 1);
        expect(created.swipeMetadata[0], {'new': 'data'});

        final padded = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, swipes: ['Hello', 'H1', 'H2'], swipeMetadata: [null, null, null], swipeIndex: 2,
        );
        padded.activeMetadata = {'at': 'index2'};
        expect(padded.swipeMetadata[2], {'at': 'index2'});
      },
    );
  });

  group('toJson / fromJson round-trip', () {
    test(
      'every field survives the round trip, and absent fields take their defaults', () {
        final basic = ChatMessage(
          text: 'Hello world', sender: 'Luna', isUser: false,
        );
        final restoredBasic = ChatMessage.fromJson(basic.toJson());
        expect(restoredBasic.text, 'Hello world');
        expect(restoredBasic.sender, 'Luna');
        expect(restoredBasic.isUser, false);
        expect(restoredBasic.swipes, ['Hello world']);
        expect(restoredBasic.swipeIndex, 0);

        final withSwipes = ChatMessage(
          text: 'Swipe 1', sender: 'Luna', isUser: false, swipes: ['Original', 'Swipe 1', 'Swipe 2'], swipeIndex: 1, swipeDurations: [100, 200, 300],
        );
        final restoredSwipes = ChatMessage.fromJson(withSwipes.toJson());
        expect(restoredSwipes.swipes, ['Original', 'Swipe 1', 'Swipe 2']);
        expect(restoredSwipes.swipeIndex, 1);
        expect(restoredSwipes.text, 'Swipe 1');
        expect(restoredSwipes.swipeDurations, [100, 200, 300]);

        final withMeta = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, metadata: {'emotion': 'happy', 'bond_delta': 5},
        );
        expect(ChatMessage.fromJson(withMeta.toJson()).metadata, {
          'emotion': 'happy', 'bond_delta': 5,
        });

        final withSwipeMeta = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, swipes: ['Hello', 'Swipe 1'], swipeMetadata: [
            null, {'swipeKey': 'swipeValue'}, null,
          ], swipeIndex: 1,
        );
        expect(ChatMessage.fromJson(withSwipeMeta.toJson()).swipeMetadata[1], {
          'swipeKey': 'swipeValue',
        });

        final withChar = ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false, characterId: 'char_luna',
        );
        expect(
          ChatMessage.fromJson(withChar.toJson()).characterId, 'char_luna',
        );
        // A null characterId is omitted rather than written.
        expect(
          ChatMessage(
            text: 'Hello', sender: 'User', isUser: true,
          ).toJson().containsKey('character_id'), isFalse,
        );

        // Defaults for what fromJson is handed.
        final defaults = ChatMessage.fromJson({
          'text': 'Hello', 'sender': 'Luna', 'is_user': false,
        });
        expect(defaults.text, 'Hello');
        expect(defaults.sender, 'Luna');
        expect(defaults.isUser, false);
        expect(defaults.swipes, ['Hello']);
        expect(defaults.swipeIndex, 0);
        expect(defaults.swipeDurations, [0]);
        expect(
          ChatMessage.fromJson({
            'text': '', 'sender': 'Luna', 'is_user': false,
          }).text, '',
        );
        expect(
          ChatMessage.fromJson({'text': 'Hello', 'is_user': false}).sender, '',
        );
        expect(
          ChatMessage.fromJson({'text': 'Hello', 'sender': 'Luna'}).isUser, false,
        );

        // swipe_metadata is written only when something in it is non-null.
        expect(
          ChatMessage(
            text: 'Hello', sender: 'Luna', isUser: false, swipeMetadata: [null, null, null],
          ).toJson().containsKey('swipe_metadata'), isFalse,
        );
        expect(
          ChatMessage(
            text: 'Hello', sender: 'Luna', isUser: false, swipeMetadata: [
              null, {'key': 'val'}, null,
            ],
          ).toJson().containsKey('swipe_metadata'), isTrue,
        );
      },
    );
  });

  group('swipeDurations', () {
    test('writing a duration pads the list to the swipe index', () {
      expect(
        ChatMessage(
          text: 'Hello', sender: 'Luna', isUser: false,
        ).swipeDurations[0], 0,
      );

      final one = ChatMessage(text: 'Hello', sender: 'Luna', isUser: false);
      one.thinkingDurationMs = 500;
      expect(one.swipeDurations.length, 1);
      expect(one.swipeDurations[0], 500);

      // A write past the end pads the earlier slots with zeros.
      final padded = ChatMessage(
        text: 'Hello', sender: 'Luna', isUser: false, swipes: ['a', 'b', 'c'], swipeIndex: 2,
      );
      padded.thinkingDurationMs = 1000;
      expect(padded.swipeDurations.length, 3);
      expect(padded.swipeDurations[2], 1000);
      expect(padded.swipeDurations[0], 0);
      expect(padded.swipeDurations[1], 0);

      // The read follows the active swipe.
      final reading = ChatMessage(
        text: 'Swipe 1', sender: 'Luna', isUser: false, swipes: ['a', 'b'], swipeDurations: [100, 500], swipeIndex: 1,
      );
      expect(reading.thinkingDurationMs, 500);
    });
  });
}
