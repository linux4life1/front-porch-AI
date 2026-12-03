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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/utils/emotion/nuanced_emotion_map.dart';

class EmotionLabels {
  static const List<String> all = [
    'admiration',
    'affection',
    'amusement',
    'anger',
    'annoyance',
    'anticipation',
    'approval',
    'caring',
    'confusion',
    'curiosity',
    'desire',
    'disappointment',
    'disapproval',
    'disgust',
    'embarrassment',
    'excitement',
    'fear',
    'gratitude',
    'grief',
    'joy',
    'love',
    'nervousness',
    'optimism',
    'pride',
    'realization',
    'relief',
    'remorse',
    'sadness',
    'surprise',
    'neutral',
  ];

  static const Map<String, String> emoji = {
    'admiration': '🤩',
    'affection': '💕',
    'amusement': '😄',
    'anger': '😠',
    'annoyance': '😤',
    'anticipation': '👀',
    'approval': '👍',
    'caring': '🤗',
    'confusion': '😕',
    'curiosity': '🧐',
    'desire': '🥵',
    'disappointment': '😞',
    'disapproval': '👎',
    'disgust': '🤢',
    'embarrassment': '😳',
    'excitement': '🤩',
    'fear': '😨',
    'gratitude': '🙏',
    'grief': '😭',
    'joy': '😁',
    'love': '😍',
    'nervousness': '😰',
    'optimism': '😊',
    'pride': '😎',
    'realization': '💡',
    'relief': '😌',
    'remorse': '😔',
    'sadness': '😢',
    'surprise': '😲',
    'neutral': '😐',
  };

  static const Map<String, String> nuancedToStandard = kNuancedEmotionToStandard;

  static String buildReclassifyPrompt(String unknownEmotion) {
    final labels = all.join(', ');
    return 'Classify the emotion "$unknownEmotion" into exactly ONE of these labels: '
        '$labels.\n'
        'Respond with ONLY the label name, nothing else.';
  }

  static Color ringColor(String? emotion) {
    if (emotion == null) return Colors.grey;
    switch (emotion.toLowerCase()) {
      case 'joy':
      case 'amusement':
      case 'excitement':
        return Colors.amber;
      case 'sadness':
      case 'grief':
      case 'disappointment':
        return Colors.blueGrey;
      case 'anger':
      case 'annoyance':
        return Colors.redAccent;
      case 'fear':
      case 'nervousness':
        return Colors.deepPurpleAccent;
      case 'affection':
      case 'love':
        return Colors.pinkAccent;
      case 'anticipation':
      case 'desire':
        return Colors.orangeAccent;
      default:
        return Colors.grey;
    }
  }
}
