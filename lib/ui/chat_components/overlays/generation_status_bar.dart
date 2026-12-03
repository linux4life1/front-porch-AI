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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import 'prompt_progress_bar.dart';

class LiveGenerationStatusBar extends StatelessWidget {
  const LiveGenerationStatusBar({super.key});

  @override
  Widget build(BuildContext context) => Consumer<ChatService>(
    builder: (context, chat, _) =>
        chat.isGenerating ? RepaintBoundary(child: GenerationStatusBar(chatService: chat)) : const SizedBox.shrink(),
  );
}

class GenerationStatusBar extends StatefulWidget {
  final ChatService chatService;
  const GenerationStatusBar({super.key, required this.chatService});

  @override
  State<GenerationStatusBar> createState() => _GenerationStatusBarState();
}

class _GenerationStatusBarState extends State<GenerationStatusBar> {
  Timer? _elapsedTimer;

  @override
  void initState() {
    super.initState();
    _elapsedTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.chatService;
    final phase = cs.generationPhase;

    final (String label, Color accentColor, IconData icon, bool showMetrics) = switch (phase) {
      GenerationPhase.preparing => (
        'Assembling prompt...',
        ChatColors.preparingOf(context),
        Icons.build_rounded,
        false,
      ),
      GenerationPhase.prefilling => _prefillLabel(cs),
      GenerationPhase.thinking => _thinkingLabel(cs),
      GenerationPhase.buffering => (
        'Buffering tokens...',
        ChatColors.bufferingOf(context),
        Icons.hourglass_top_rounded,
        true,
      ),
      GenerationPhase.generating => (
        'Generating response...',
        ChatColors.generatingOf(context),
        Icons.bolt_rounded,
        true,
      ),
      GenerationPhase.impersonating => (
        'Writing your reply…',
        AppColors.porchAmberOf(context),
        Icons.auto_fix_high,
        false,
      ),
      GenerationPhase.idle => ('Idle', AppColors.textTertiary(context), Icons.check_rounded, false),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        border: Border(top: BorderSide(color: AppColors.borderOf(context).withValues(alpha: 0.3))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: phase == GenerationPhase.prefilling || phase == GenerationPhase.preparing
                    ? PulsingIcon(icon: icon, color: accentColor)
                    : Icon(icon, size: 16, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: accentColor.withValues(alpha: 0.9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showMetrics) ...[
                Text(
                  '${cs.tokensPerSecond.toStringAsFixed(1)} t/s',
                  style: TextStyle(
                    color: ChatColors.speedOf(context),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${cs.tokensGenerated} / ${cs.maxTokens}',
                  style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11, fontFamily: 'monospace'),
                ),
                const SizedBox(width: 10),
                Text(
                  '${(cs.generationProgress * 100).toInt()}%',
                  style: TextStyle(color: accentColor, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: _buildProgressBar(cs, phase, accentColor)),
        ],
      ),
    );
  }

  Widget _buildProgressBar(ChatService cs, GenerationPhase phase, Color accentColor) {
    if (phase == GenerationPhase.generating || phase == GenerationPhase.buffering) {
      return LinearProgressIndicator(
        value: cs.generationProgress,
        minHeight: 4,
        backgroundColor: AppColors.borderOf(context).withValues(alpha: 0.08),
        valueColor: AlwaysStoppedAnimation<Color>(
          Color.lerp(accentColor, ChatColors.generatingOf(context), cs.generationProgress)!,
        ),
      );
    }
    if (phase == GenerationPhase.prefilling) {
      final live = cs.activeLiveProgress;
      final estimated = live?.estimatedPromptFraction(
        tokensPerSecond: _prefillSpeed(cs),
        requestElapsed: _ownRequestElapsed(cs),
      );
      if (live != null && estimated != null) {
        return PromptProgressBar(
          confirmed: live.confirmedFraction() ?? 0,
          estimated: estimated,
          passEpoch: live.passEpoch,
          color: accentColor,
        );
      }
    }
    return LinearProgressIndicator(
      minHeight: 4,
      backgroundColor: AppColors.hairlineOf(context, 0.08),
      valueColor: AlwaysStoppedAnimation<Color>(accentColor.withValues(alpha: 0.7)),
    );
  }

  (String, Color, IconData, bool) _prefillLabel(ChatService cs) {
    final elapsed = cs.prefillElapsedSeconds;
    final elapsedStr = elapsed >= 1 ? ' (${elapsed.toInt()}s)' : '';
    final color = ChatColors.prefillingOf(context);

    final live = cs.activeLiveProgress;
    final String? busyWith = cs.isSummaryGenerating
        ? 'journal pass'
        : (cs.isGrowthPassRunning ? 'growth pass' : live?.heldBy);
    final queueNote = (live != null && live.isFresh && live.waitingCount > 0)
        ? ' — ${live.waitingCount} request${live.waitingCount == 1 ? '' : 's'} queued'
        : '';

    if (live != null && live.isFresh && live.promptTotal > 0) {
      final confirmed = live.confirmedFraction() ?? 0;
      final rawDone = confirmed >= 1.0;
      final pct = (confirmed * 100).toInt();
      final counts = '${_fmtExact(live.promptConfirmed)} / ${_fmtExact(live.promptTotal)} tokens';
      final left = busyWith == null
          ? _fmtLeft(
              live.estimatedPromptSecondsLeft(
                tokensPerSecond: _prefillSpeed(cs),
                requestElapsed: _ownRequestElapsed(cs),
              ),
            )
          : '';
      if (busyWith != null) {
        final stage = live.genTotal > 0
            ? 'writing (${live.genCurrent} tokens)'
            : (rawDone ? 'finishing up' : 'reading $counts ($pct%)');
        return ('Waiting — $busyWith is using the model: $stage$elapsedStr', color, Icons.hourglass_top_rounded, false);
      }
      if (!rawDone) {
        return ('Reading prompt — $counts ($pct%)$left$elapsedStr$queueNote', color, Icons.memory_rounded, false);
      }
      return (
        live.genTotal > 0
            ? 'Starting the reply — ${live.genCurrent} tokens written$elapsedStr$queueNote'
            : 'Prompt read — starting the reply…$elapsedStr$queueNote',
        color,
        Icons.bolt_rounded,
        false,
      );
    }

    if (!cs.prefillMetricsAreMeasured) {
      final label = busyWith != null
          ? 'Waiting — $busyWith is using the model$elapsedStr'
          : 'Processing prompt$elapsedStr$queueNote';
      return (label, color, Icons.memory_rounded, false);
    }
    final promptTokens = cs.prefillPromptTokens;
    String tokenStr = '';
    if (promptTokens > 0) {
      tokenStr = '~${_fmtTokens(promptTokens)} tokens';
    }
    final perf = cs.lastPerfData;
    String speedStr = '';
    if (perf != null) {
      final idle = perf['idle'];
      if (idle == 0) {
        final speed = perf['last_process_speed'];
        if (speed != null && speed is num && speed > 0) {
          speedStr = '~${speed.toStringAsFixed(0)} t/s';
        }
      }
    }
    final parts = <String>[if (tokenStr.isNotEmpty) tokenStr, if (speedStr.isNotEmpty) speedStr];
    final detail = parts.isNotEmpty ? ' — ${parts.join(', ')}' : '';
    final label = busyWith != null
        ? 'Waiting — $busyWith is using the model$elapsedStr'
        : 'Processing prompt$elapsedStr$detail';
    return (label, color, Icons.memory_rounded, false);
  }

  String _fmtTokens(int n) {
    if (n >= 10000) return '${(n / 1000).toStringAsFixed(0)}K';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  String _fmtExact(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

  String _fmtLeft(double? seconds) {
    if (seconds == null || seconds.isNaN || seconds.isInfinite) return '';
    if (seconds < 60) {
      return ' · ~${((seconds / 5).ceil() * 5).clamp(5, 60)}s left';
    }
    return ' · ~${(seconds / 60).ceil()} min left';
  }

  Duration? _ownRequestElapsed(ChatService cs) {
    if (cs.isSummaryGenerating || cs.isGrowthPassRunning) return null;
    if (cs.activeLiveProgress?.heldBy != null) return null;
    final seconds = cs.prefillElapsedSeconds;
    if (seconds <= 0) return null;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  double? _prefillSpeed(ChatService cs) {
    if (!cs.prefillMetricsAreMeasured) return null;
    final speed = cs.lastPerfData?['last_process_speed'];
    return (speed is num && speed > 0) ? speed.toDouble() : null;
  }

  (String, Color, IconData, bool) _thinkingLabel(ChatService cs) {
    final tokens = cs.tokensGenerated;
    final tps = cs.tokensPerSecond;
    String detail = '';
    if (tokens > 0 && tps > 0) {
      detail = ' — ${tps.toStringAsFixed(1)} t/s, $tokens tokens';
    } else if (tokens > 0) {
      detail = ' — $tokens tokens';
    }
    return ('Model is thinking...$detail', ChatColors.thinkingOf(context), Icons.psychology_rounded, false);
  }
}

class PulsingIcon extends StatefulWidget {
  final IconData icon;
  final Color color;
  const PulsingIcon({super.key, required this.icon, required this.color});

  @override
  State<PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<PulsingIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: 0.4 + (_controller.value * 0.6),
          child: Icon(widget.icon, size: 16, color: widget.color),
        );
      },
    );
  }
}
