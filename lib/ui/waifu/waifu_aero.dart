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

import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/legacy.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

Future<bool> editAtmosphere(BuildContext context, WaifuSession s) async {
  var twilight = s.twilight, rain = s.rain;
  var blur = s.glassBlur, opacity = s.glassOpacity;
  final accepted = await showWarmDialogOf<bool>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => WarmDialog(
        title: 'Atmosphere',
        icon: Icons.auto_awesome,
        width: 380,
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Moonlight')),
                  ButtonSegment(value: true, label: Text('Twilight')),
                ],
                selected: {twilight},
                onSelectionChanged: (v) => set(() => twilight = v.first),
              ),
              const SizedBox(height: 18),
              Text('Glass blur · ${blur.round()} px'),
              Slider(value: blur, max: 24, divisions: 24, onChanged: (v) => set(() => blur = v)),
              Text('Glass opacity · ${(opacity * 100).round()}%'),
              Slider(value: opacity, min: .28, max: .9, divisions: 62, onChanged: (v) => set(() => opacity = v)),
              SwitchListTile(
                title: const Text('Rain'),
                subtitle: const Text('Pauses during generation and when the window loses focus.'),
                value: rain,
                onChanged: (v) => set(() => rain = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apply')),
        ],
      ),
    ),
  );
  if (accepted != true) return false;
  s
    ..twilight = twilight
    ..rain = rain
    ..glassBlur = blur
    ..glassOpacity = opacity;
  return true;
}

class AeroGlass extends StatelessWidget {
  const AeroGlass(this.session, {super.key, required this.child, this.lit = false, this.tint, this.solid = false});
  final WaifuSession? session;
  final Widget child;
  final bool lit, solid;
  final Color? tint;
  @override
  Widget build(BuildContext context) {
    final ice = tint ?? AppColors.frostAccentOf(context);
    final light = Theme.of(context).brightness == Brightness.light;
    final shine = light ? AppColors.surfaceOf(context) : AppColors.textPrimary(context);
    final base = _mix(AppColors.cardOf(context), ice, lit ? .26 : .09);
    final alpha = solid ? .88 : session?.glassOpacity ?? .54;
    final blur = session?.glassBlur ?? 20.0;
    final radius = BorderRadius.circular(solid ? 10 : 14);
    final pane = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _mix(base, shine, .27).withValues(alpha: alpha),
            base.withValues(alpha: alpha),
            base.withValues(alpha: alpha),
            _mix(base, ice, .12).withValues(alpha: alpha),
          ],
          stops: const [0, .13, .85, 1],
        ),
        border: Border.all(color: lit ? ice : _mix(shine, ice, .32).withValues(alpha: .52)),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [shine.withValues(alpha: .09), shine.withValues(alpha: .05), shine.withValues(alpha: 0)],
            stops: const [0, .22, .222],
          ),
        ),
        child: child,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (lit ? ice : Theme.of(context).shadowColor).withValues(alpha: lit ? .39 : .22),
            blurRadius: lit ? 13 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: solid || blur == 0
            ? pane
            : BackdropFilter.grouped(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: pane,
              ),
      ),
    );
  }
}

class StudioSky extends StatefulWidget {
  const StudioSky({super.key, this.session});
  final WaifuSession? session;
  @override
  State<StudioSky> createState() => _StudioSkyState();
}

class _StudioSkyState extends State<StudioSky> with WindowListener, WidgetsBindingObserver {
  bool focused = false, visible = true;
  int revision = 0;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    WidgetsBinding.instance.addObserver(this);
    _focus();
  }

  Future<void> _focus() async {
    final initial = revision;
    try {
      final value = await windowManager.isFocused();
      if (mounted && initial == revision) setState(() => focused = value);
    } on MissingPluginException {
      /* Static skyline on unsupported hosts. */
    } on PlatformException catch (e) {
      debugPrint('Studio focus: $e');
    }
  }

  @override
  void onWindowFocus() {
    revision++;
    setState(() => focused = true);
  }

  @override
  void onWindowBlur() {
    revision++;
    setState(() => focused = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => setState(() => visible = state == AppLifecycleState.resumed);
  @override
  void dispose() {
    windowManager.removeListener(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final ice = AppColors.frostAccentOf(context);
    final bg = AppColors.backgroundOf(context);
    final shine = Theme.of(context).brightness == Brightness.dark ? AppColors.textPrimary(context) : AppColors.cardOf(context);
    final horizon = (s?.twilight ?? false) ? AppColors.porchHoneyOf(context) : AppColors.verifiedAccentOf(context);
    final moving =
        (s?.rain ?? true) &&
        focused &&
        visible &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !(s?.running ?? false) &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _City(bg, ice, horizon, shine, (s?.twilight ?? false)))),
          if (moving)
            ExcludeFocus(
              child: GameWidget.controlled(key: ValueKey(shine), gameFactory: () => _Rain(shine), autofocus: false),
            ),
        ],
      ),
    );
  }
}

class _Rain extends FlameGame {
  _Rain(this.ink);
  final Color ink;
  final drops = List.generate(175, (i) => (i * 47 % 179 / 179, i * 79 % 181 / 181, 4.0 + i % 12));
  late final brush = Paint()..color = ink.withValues(alpha: .32);
  double elapsed = 0;
  @override
  Color backgroundColor() => ink.withValues(alpha: 0);
  @override
  void update(double dt) {
    super.update(dt);
    elapsed += min(dt, .1);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    for (final (x, y, len) in drops) {
      final p = Offset(x * size.x, (y * size.y + elapsed * len * 32) % (size.y + 20) - 20);
      canvas.drawLine(p, p + Offset(-2, len), brush);
    }
  }
}

class _City extends CustomPainter {
  const _City(this.bg, this.ice, this.horizon, this.shine, this.twilight);
  final Color bg, ice, horizon, shine;
  final bool twilight;
  @override
  bool shouldRepaint(_City old) => (bg, ice, horizon, shine, twilight) != (old.bg, old.ice, old.horizon, old.shine, old.twilight);
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, bounds = Offset.zero & size;
    final r = Random(16);
    final p = Paint();
    final blue = HSLColor.fromColor(ice).withHue(twilight ? 255 : 222).toColor();
    final dusk = HSLColor.fromColor(horizon).withHue(twilight ? 322 : 189).toColor();
    final light = bg.computeLuminance() > .45;
    final deep = _mix(bg, blue, light ? .16 : .35);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [deep, _mix(bg, blue, .68), _mix(dusk, shine, .24), _mix(horizon, shine, .44), deep],
          stops: const [0, .23, .4, .5, 1],
        ).createShader(bounds),
    );
    void glow(double x, double y, double radius, Color color) {
      final rect = Rect.fromCircle(center: Offset(x, y), radius: radius);
      canvas.drawOval(rect, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(rect));
    }

    glow(w * .79, h * .37, h * .38, shine.withValues(alpha: .45));
    for (int i = 0; i < 480; i++) {
      canvas.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * h * .42), r.nextDouble() * 1.3, p..color = shine.withValues(alpha: .7));
    }
    for (int layer = 0; layer < 3; layer++) {
      for (double x = -5; x < w;) {
        final width = 12 + r.nextDouble() * (24 + layer * 16);
        final y = h * (.53 + layer * .055 - r.nextDouble() * .17);
        final tower = _mix(deep, bg, .16 + layer * .28);
        p.color = tower.withValues(alpha: .52 + .21 * layer);
        canvas.drawRect(Rect.fromLTRB(x, y, x + width, h), p);
        if (r.nextBool()) {
          canvas.drawRect(Rect.fromLTWH(x + width / 2, y - 19, 2, 19), p);
          glow(x + width / 2, y - 19, 6, horizon);
        }
        for (double j = x + 4; j < x + width - 4; j += 7) {
          for (double k = y + 6; k < h; k += 10) {
            if (r.nextDouble() < .46) canvas.drawRect(Rect.fromLTWH(j, k, 3, 4), p..color = (r.nextBool() ? shine : horizon).withValues(alpha: .54));
          }
        }
        x += width + 2;
      }
    }
    for (int i = 0; i < 100; i++) {
      glow(r.nextDouble() * w, h * (.55 + r.nextDouble() * .45), 5 + r.nextDouble() * 20, (r.nextBool() ? ice : horizon).withValues(alpha: .56));
    }
  }
}

class AeroAction extends StatelessWidget {
  const AeroAction({super.key, required this.press, required this.label, required this.icon});
  final VoidCallback press;
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final ice = AppColors.frostAccentOf(context);
    final bg = AppColors.surfaceOf(context);
    final edge = AppColors.textPrimary(context);
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: ice),
          boxShadow: [BoxShadow(color: ice.withValues(alpha: .26), blurRadius: 10)],
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .47, .5, 1],
            colors: [_mix(bg, ice, .54), _mix(bg, ice, .32), _mix(bg, ice, .13), _mix(bg, ice, .49)],
          ),
        ),
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: edge, minimumSize: const Size(0, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          onPressed: press,
          icon: Icon(icon, size: 17),
          label: Text(label),
        ),
      ),
    );
  }
}
