import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/remote_flags.dart';
import 'country_names.dart';
import 'shield_button.dart' show ShieldState;
import 'widgets.dart';

/// Ali Access Max's claymation look: dark chocolate clay, gold clay rims
/// and colored clay tiles, as in the home screen's artwork.
abstract final class Clay {
  // Chocolate clay, from the ground of the artwork.
  static const ground = Color(0xFF341E1C);
  static const dark = Color(0xFF2B1A18);
  static const choc = Color(0xFF3D2723);
  static const chocLight = Color(0xFF55372F);
  static const chocDeep = Color(0xFF1F1210);

  // Gold clay.
  static const goldLight = Color(0xFFFFD36B);
  static const gold = Color(0xFFF2A93B);
  static const goldDeep = Color(0xFFB8711C);

  static const cream = Color(0xFFF8EAD2);
  static const creamMuted = Color(0xFFCDB89E);

  // Tiles.
  static const purple = Color(0xFF8A4CC0);
  static const purpleLight = Color(0xFFB57CE3);
  static const purpleDeep = Color(0xFF55267F);
  static const teal = Color(0xFF2A9CAB);
  static const tealLight = Color(0xFF63CBD3);
  static const tealDeep = Color(0xFF15697A);
  static const orange = Color(0xFFE6722B);
  static const orangeLight = Color(0xFFF8A35A);
  static const orangeDeep = Color(0xFFA6461A);

  // Signals.
  static const green = Color(0xFF55D93F);
  static const blue = Color(0xFF2F8CF0);
  static const amber = Color(0xFFF39A2B);
  static const red = Color(0xFFFF4D4D);
  static const grey = Color(0xFF8C7F78);

  static const background = 'assets/clay/home_bg.webp';
  static const texture = 'assets/clay/clay_texture.webp';

  /// Width over height of the background artwork.
  static const backgroundAspect = 848 / 1264;

  /// The empty clay hollow in the artwork that holds the power button, as
  /// fractions of the artwork's width and height.
  static const hollowX = 0.4965;
  static const hollowY = 0.4217;
  static const hollowRadius = 0.188;

  /// The rounded font of the artwork's title.
  static const font = 'Fredoka';

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w600,
    Color color = cream,
  }) => TextStyle(
    fontFamily: font,
    fontFamilyFallback: const ['Vazirmatn'],
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.1,
    shadows: [
      Shadow(
        color: Colors.black.withValues(alpha: 0.45),
        offset: Offset(0, size * 0.06),
        blurRadius: size * 0.08,
      ),
    ],
  );

  /// A clay fill: light at the top, deep at the bottom.
  static LinearGradient fill(Color light, Color base, Color deep) =>
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [light, base, deep],
        stops: const [0, 0.45, 1],
      );

  static LinearGradient get chocFill => fill(chocLight, choc, dark);
  static LinearGradient get goldFill => fill(goldLight, gold, goldDeep);
}

/// A lump of clay: a rounded shape with a soft drop shadow, a light rim at
/// the top, a shade at the bottom and the fingerprint texture of
/// plasticine.
class ClayBox extends StatelessWidget {
  const ClayBox({
    super.key,
    required this.gradient,
    this.child,
    this.radius = 22,
    this.padding = EdgeInsets.zero,
    this.width,
    this.height,
    this.elevation = 1,
    this.circle = false,
    this.glow,
    this.textured = true,
    this.inset = false,
  });

  final Gradient gradient;
  final Widget? child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;

  /// 0 for flat, 1 for a lump resting on the ground.
  final double elevation;
  final bool circle;

  /// A colored light around it.
  final Color? glow;
  final bool textured;

  /// Pressed into the clay instead of lying on it.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final shape = circle
        ? const BoxDecoration(shape: BoxShape.circle)
        : BoxDecoration(borderRadius: BorderRadius.circular(radius));
    final border = circle ? null : BorderRadius.circular(radius);
    return Container(
      width: width,
      height: height,
      decoration: shape.copyWith(
        gradient: gradient,
        boxShadow: [
          if (glow != null)
            BoxShadow(color: glow!, blurRadius: 26, spreadRadius: 2),
          if (elevation > 0 && !inset) ...[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45 * elevation),
              blurRadius: 14 * elevation,
              offset: Offset(0, 7 * elevation),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25 * elevation),
              blurRadius: 3,
              offset: Offset(0, 2 * elevation),
            ),
          ],
          if (inset)
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.10),
              blurRadius: 2,
              offset: const Offset(0, 1.5),
            ),
        ],
      ),
      foregroundDecoration: null,
      child: ClipRRect(
        borderRadius: border ?? BorderRadius.zero,
        clipper: circle ? _CircleClip() : null,
        child: CustomPaint(
          foregroundPainter: _ClayGloss(
            radius: radius,
            circle: circle,
            inset: inset,
          ),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (textured)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.22,
                      child: Image.asset(
                        Clay.texture,
                        repeat: ImageRepeat.repeat,
                        fit: BoxFit.none,
                        scale: 2,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (_, _, _) => const SizedBox(),
                      ),
                    ),
                  ),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleClip extends CustomClipper<RRect> {
  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Offset.zero & size,
    Radius.circular(size.shortestSide / 2),
  );

  @override
  bool shouldReclip(_CircleClip old) => false;
}

/// The bevel of a lump of clay: a soft light along the top edge and a shade
/// along the bottom (reversed when pressed in).
class _ClayGloss extends CustomPainter {
  _ClayGloss({required this.radius, required this.circle, required this.inset});

  final double radius;
  final bool circle;
  final bool inset;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = circle ? size.shortestSide / 2 : radius;
    final w = math.max(2.0, math.min(size.shortestSide * 0.06, 6.0));
    final rr = RRect.fromRectAndRadius(
      rect.deflate(w / 2),
      Radius.circular(math.max(0, r - w / 2)),
    );
    final light = Colors.white.withValues(alpha: inset ? 0.0 : 0.30);
    final shade = Colors.black.withValues(alpha: inset ? 0.55 : 0.35);
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.6)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: inset
              ? [shade, Colors.transparent, Colors.white.withValues(alpha: 0.10)]
              : [light, Colors.transparent, shade],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
    if (!inset) {
      // A soft sheen on the upper half.
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: 0.10),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_ClayGloss old) =>
      old.radius != radius || old.circle != circle || old.inset != inset;
}

/// Shrinks a little while held, like soft clay pressed by a finger.
class ClayPress extends StatefulWidget {
  const ClayPress({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.tooltip = '',
    this.semanticLabel,
    this.autofocus = false,
    this.radius = 22,
    this.circle = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String tooltip;
  final String? semanticLabel;
  final bool autofocus;
  final double radius;
  final bool circle;

  @override
  State<ClayPress> createState() => _ClayPressState();
}

class _ClayPressState extends State<ClayPress> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down && mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget body = AnimatedScale(
      scale: _down ? 0.94 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: widget.child,
    );
    body = Material(
      type: MaterialType.transparency,
      child: InkWell(
        autofocus: widget.autofocus,
        customBorder: widget.circle
            ? const CircleBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(widget.radius),
              ),
        splashColor: Clay.goldLight.withValues(alpha: 0.10),
        highlightColor: Colors.transparent,
        focusColor: Clay.goldLight.withValues(alpha: 0.18),
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onTap!();
              }
            : null,
        onLongPress: widget.onLongPress,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: () => _set(false),
        child: body,
      ),
    );
    if (widget.tooltip.isNotEmpty) {
      body = Tooltip(message: widget.tooltip, child: body);
    }
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: body,
    );
  }
}

/// A round dark clay button with an icon, like the menu and bell buttons.
class ClayIconButton extends StatelessWidget {
  const ClayIconButton({
    super.key,
    required this.size,
    required this.onTap,
    required this.tooltip,
    required this.child,
    this.dot = false,
  });

  final double size;
  final VoidCallback? onTap;
  final String tooltip;
  final Widget child;

  /// A red dot in the corner: something new.
  final bool dot;

  @override
  Widget build(BuildContext context) => ClayPress(
    onTap: onTap,
    tooltip: tooltip,
    semanticLabel: tooltip,
    radius: size * 0.32,
    child: SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClayBox(
            width: size,
            height: size,
            radius: size * 0.32,
            gradient: Clay.fill(
              const Color(0xFF4A3330),
              const Color(0xFF33221F),
              const Color(0xFF221513),
            ),
            child: Center(child: child),
          ),
          if (dot)
            Positioned(
              right: size * 0.12,
              top: size * 0.12,
              child: Container(
                width: size * 0.22,
                height: size * 0.22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(
                    center: Alignment(-0.3, -0.4),
                    colors: [Color(0xFFFF8A80), Color(0xFFE5261F)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 3,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Three cream clay bars: the menu.
class ClayMenuIcon extends StatelessWidget {
  const ClayMenuIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size * 0.8,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            height: size * 0.17,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size),
              gradient: Clay.fill(
                const Color(0xFFFFF1D9),
                const Color(0xFFF1D9B5),
                const Color(0xFFC9A57C),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 2,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The big gold power button: a dark clay disk with a gold power sign in a
/// glowing gold ring. The ring glows steadily while connected, pulses while
/// connecting and is dim while off; red when the traffic is held or it
/// fails.
class ClayPowerButton extends StatefulWidget {
  const ClayPowerButton({
    super.key,
    required this.state,
    required this.onPressed,
    required this.size,
    this.tooltip = '',
    this.autofocus = false,
    this.enabled = true,
  });

  final ShieldState state;
  final VoidCallback onPressed;
  final double size;
  final String tooltip;
  final bool autofocus;
  final bool enabled;

  @override
  State<ClayPowerButton> createState() => _ClayPowerButtonState();
}

class _ClayPowerButtonState extends State<ClayPowerButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ClayPowerButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Moves only while connecting, and not with the system's animations off.
  void _sync() {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.state == ShieldState.connecting && !still) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating || _pulse.value != 0) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.size;
    return ClayPress(
      onTap: widget.enabled ? widget.onPressed : null,
      tooltip: widget.tooltip,
      semanticLabel: widget.tooltip,
      autofocus: widget.autofocus,
      circle: true,
      child: SizedBox.square(
        dimension: d,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => CustomPaint(
              painter: _PowerPainter(
                state: widget.state,
                pulse: widget.state == ShieldState.connecting
                    ? (_pulse.isAnimating ? _pulse.value : 0.6)
                    : 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PowerPainter extends CustomPainter {
  _PowerPainter({required this.state, required this.pulse});

  final ShieldState state;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final error = state == ShieldState.error;
    final off = state == ShieldState.off;
    // How brightly the ring glows.
    final glow = switch (state) {
      ShieldState.connected => 1.0,
      ShieldState.connecting => 0.35 + 0.65 * pulse,
      ShieldState.error => 0.8,
      ShieldState.off => 0.0,
    };
    final light = error ? const Color(0xFFFF9A8A) : Clay.goldLight;
    final base = error ? const Color(0xFFE5483A) : Clay.gold;
    final deep = error ? const Color(0xFF8E1F18) : Clay.goldDeep;
    final ringR = r * 0.92;
    final ringW = r * 0.11;

    // The glow around the ring: a wide warm haze and a tight bright halo.
    if (glow > 0) {
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..color = (error ? const Color(0xFFFF5A3C) : const Color(0xFFFFA81F))
              .withValues(alpha: 0.65 * glow)
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW * 3.4
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.15),
      );
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..color = light.withValues(alpha: 0.85 * glow)
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW * 1.5
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05),
      );
    }
    // The ring: gold clay, bright when lit.
    final ringRect = Rect.fromCircle(center: c, radius: ringR + ringW / 2);
    final litColors = error
        ? const [Color(0xFFFFC2B0), Color(0xFFFF6A4D), Color(0xFFC0301F)]
        : const [Color(0xFFFFF1A8), Color(0xFFFFC940), Color(0xFFF08C14)];
    final dimColors = [const Color(0xFFC79A4C), const Color(0xFF9C6A25), deep];
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (var i = 0; i < 3; i++)
              Color.lerp(dimColors[i], litColors[i], off ? 0 : 0.35 + 0.65 * glow)!,
          ],
          stops: const [0, 0.45, 1],
        ).createShader(ringRect),
    );
    if (glow > 0) {
      // The hot core of the lit ring.
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW * 0.4
          ..color = const Color(0xFFFFF6C8).withValues(alpha: 0.8 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, ringW * 0.2),
      );
    }

    // The dark clay disk inside, with its drop shadow.
    final diskR = ringR - ringW * 0.5 - r * 0.035;
    canvas.drawCircle(
      c.translate(0, r * 0.03),
      diskR,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
    );
    final diskRect = Rect.fromCircle(center: c, radius: diskR);
    canvas.drawCircle(
      c,
      diskR,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.25, -0.45),
          radius: 1.05,
          colors: [Color(0xFF4E3632), Color(0xFF33221F), Color(0xFF1C110F)],
          stops: [0, 0.6, 1],
        ).createShader(diskRect),
    );
    // Its bevel.
    canvas.drawCircle(
      c,
      diskR - r * 0.02,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.02)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.4),
          ],
        ).createShader(diskRect),
    );

    if (glow > 0) {
      // The ring's light falling on the rim of the disk.
      canvas.drawCircle(
        c,
        diskR - r * 0.01,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.06
          ..color = base.withValues(alpha: 0.45 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
      );
    }

    // The power sign: a thick gold clay arc and bar.
    final iconR = diskR * 0.46;
    final stroke = diskR * 0.17;
    final iconColor = off
        ? const Color(0xFFC9A05A)
        : error
        ? const Color(0xFFFF8A7A)
        : Clay.goldLight;
    final iconRect = Rect.fromCircle(center: c, radius: iconR + stroke);
    Paint sign(Color color, {double blur = 0}) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..color = color
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    void drawSign(Paint paint, Offset shift) {
      canvas.drawArc(
        Rect.fromCircle(center: c + shift, radius: iconR),
        -math.pi / 2 + 0.62,
        2 * math.pi - 1.24,
        false,
        paint,
      );
      canvas.drawLine(
        c + shift + Offset(0, -iconR - stroke * 0.25),
        c + shift + Offset(0, -iconR * 0.15),
        paint,
      );
    }

    // Shadow under the sign, then its glow, then the clay.
    drawSign(
      sign(Colors.black.withValues(alpha: 0.55), blur: stroke * 0.25),
      Offset(0, stroke * 0.22),
    );
    if (glow > 0) {
      drawSign(
        sign(iconColor.withValues(alpha: 0.5 * glow), blur: stroke * 0.7),
        Offset.zero,
      );
    }
    drawSign(
      sign(iconColor)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: off
              ? [const Color(0xFFE0BC78), const Color(0xFFA9792E)]
              : error
              ? [const Color(0xFFFFC2B8), const Color(0xFFD0392C)]
              : [const Color(0xFFFFF0A8), Clay.gold, const Color(0xFFE08A1E)],
        ).createShader(iconRect),
      Offset.zero,
    );
    // A highlight along the top of the clay sign.
    final hl = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke * 0.22
      ..color = Colors.white.withValues(alpha: off ? 0.25 : 0.55);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: iconR - stroke * 0.18),
      math.pi + 0.55,
      0.75,
      false,
      hl,
    );
  }

  @override
  bool shouldRepaint(_PowerPainter old) =>
      old.state != state || old.pulse != pulse;
}

/// The pill under the power button: a dot in the state's color and the
/// state, in dark clay with a gold clay rim.
class ClayStatusPill extends StatelessWidget {
  const ClayStatusPill({
    super.key,
    required this.state,
    required this.text,
    required this.scale,
    this.onTap,
  });

  final ShieldState state;
  final String text;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final dot = switch (state) {
      ShieldState.connected => Clay.green,
      ShieldState.connecting => Clay.amber,
      ShieldState.error => Clay.red,
      ShieldState.off => Clay.grey,
    };
    final h = 44 * s;
    return ClayPress(
      onTap: onTap,
      radius: h,
      child: ClayBox(
        height: h,
        radius: h / 2,
        gradient: Clay.goldFill,
        padding: EdgeInsets.all(4 * s),
        child: ClayBox(
          radius: h / 2,
          gradient: Clay.chocFill,
          elevation: 0.5,
          padding: EdgeInsets.symmetric(horizontal: 18 * s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16 * s,
                height: 16 * s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.4),
                    colors: [Color.lerp(dot, Colors.white, 0.45)!, dot],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: dot.withValues(alpha: 0.7),
                      blurRadius: 8 * s,
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12 * s),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Clay.text(19 * s, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mbps (or Kbps under one) for a rate in bytes per second.
(String, String) clayRate(int bytesPerSecond) {
  final bits = bytesPerSecond * 8.0;
  if (bits >= 1e6) {
    final m = bits / 1e6;
    return (m >= 1000 ? m.toStringAsFixed(0) : m.toStringAsFixed(1), 'Mbps');
  }
  return ((bits / 1e3).toStringAsFixed(0), 'Kbps');
}

/// The dark clay bar of the live speeds and the delay.
class ClayStatsBar extends StatelessWidget {
  const ClayStatsBar({
    super.key,
    required this.down,
    required this.up,
    required this.pingMs,
    required this.scale,
    this.downLabel = '',
    this.upLabel = '',
    this.pingLabel = '',
    this.onPing,
    this.pinging = false,
  });

  final int down;
  final int up;

  /// The last delay; null for none.
  final int? pingMs;
  final double scale;
  final String downLabel;
  final String upLabel;
  final String pingLabel;
  final VoidCallback? onPing;
  final bool pinging;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    Widget cell(Widget icon, String value, String unit, String label) =>
        Expanded(
          child: Semantics(
            label: '$label $value $unit',
            excludeSemantics: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                SizedBox(width: 7 * s),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: value,
                              style: Clay.text(17 * s, weight: FontWeight.w700),
                            ),
                            TextSpan(
                              text: ' $unit',
                              style: Clay.text(
                                13 * s,
                                weight: FontWeight.w500,
                                color: Clay.creamMuted,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    Widget divider() => Container(
      width: 2,
      margin: EdgeInsets.symmetric(vertical: 11 * s),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.5),
            Colors.white.withValues(alpha: 0.10),
          ],
        ),
      ),
    );
    final (dv, du) = clayRate(down);
    final (uv, uu) = clayRate(up);
    final icon = 24 * s;
    return ClayBox(
      height: 50 * s,
      radius: 25 * s,
      gradient: Clay.fill(
        const Color(0xFF4A3330),
        const Color(0xFF35231F),
        const Color(0xFF241614),
      ),
      padding: EdgeInsets.symmetric(horizontal: 6 * s),
      child: Row(
        children: [
          cell(
            ClayArrow(size: icon, color: Clay.green, down: true),
            dv,
            du,
            downLabel,
          ),
          divider(),
          cell(
            ClayArrow(size: icon, color: Clay.blue, down: false),
            uv,
            uu,
            upLabel,
          ),
          divider(),
          Expanded(
            child: InkWell(
              onTap: onPing,
              borderRadius: BorderRadius.circular(20 * s),
              child: Row(
                children: [
                  cell(
                    pinging
                        ? SizedBox.square(
                            dimension: icon * 0.8,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Clay.amber,
                            ),
                          )
                        : ClayGauge(size: icon, ms: pingMs),
                    pingMs == null || pingMs! <= 0 ? '--' : '$pingMs',
                    'ms',
                    pingLabel,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A clay arrow into (download) or out of (upload) a tray.
class ClayArrow extends StatelessWidget {
  const ClayArrow({
    super.key,
    required this.size,
    required this.color,
    required this.down,
  });

  final double size;
  final Color color;
  final bool down;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _ArrowPainter(color: color, down: down),
  );
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({required this.color, required this.down});

  final Color color;
  final bool down;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = w * 0.15;
    Paint p(Color c, {double blur = 0}) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    void draw(Paint paint, Offset o) {
      final tray = Path()
        ..moveTo(w * 0.14, w * 0.62)
        ..lineTo(w * 0.14, w * 0.86)
        ..lineTo(w * 0.86, w * 0.86)
        ..lineTo(w * 0.86, w * 0.62);
      final shaft = Path()
        ..moveTo(w * 0.5, w * (down ? 0.10 : 0.66))
        ..lineTo(w * 0.5, w * (down ? 0.64 : 0.12));
      final head = down
          ? (Path()
              ..moveTo(w * 0.28, w * 0.42)
              ..lineTo(w * 0.5, w * 0.64)
              ..lineTo(w * 0.72, w * 0.42))
          : (Path()
              ..moveTo(w * 0.28, w * 0.34)
              ..lineTo(w * 0.5, w * 0.12)
              ..lineTo(w * 0.72, w * 0.34));
      for (final path in [tray, shaft, head]) {
        canvas.drawPath(path.shift(o), paint);
      }
    }

    draw(
      p(Colors.black.withValues(alpha: 0.5), blur: stroke * 0.3),
      Offset(0, stroke * 0.3),
    );
    draw(p(color), Offset.zero);
    draw(
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.3
        ..strokeCap = StrokeCap.round,
      Offset(-stroke * 0.12, -stroke * 0.15),
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.color != color || old.down != down;
}

/// An orange clay speedometer whose needle follows the delay.
class ClayGauge extends StatelessWidget {
  const ClayGauge({super.key, required this.size, required this.ms});

  final double size;
  final int? ms;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GaugePainter(ms),
  );
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.ms);

  final int? ms;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, w * 0.68);
    final r = w * 0.40;
    final stroke = w * 0.14;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      rect.shift(Offset(0, stroke * 0.3)),
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.3),
    );
    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      arc
        ..shader = const SweepGradient(
          startAngle: math.pi,
          endAngle: 2 * math.pi,
          colors: [Color(0xFFFFB347), Clay.amber, Color(0xFFE5532A)],
        ).createShader(rect),
    );
    // The needle: low delay to the left, high to the right.
    final v = ms == null || ms! <= 0 ? 0.5 : (ms! / 600).clamp(0.05, 1.0);
    final angle = math.pi + math.pi * v;
    final tip = c + Offset(math.cos(angle), math.sin(angle)) * r * 0.85;
    canvas.drawLine(
      c,
      tip,
      Paint()
        ..color = Clay.amber
        ..strokeWidth = stroke * 0.8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, stroke * 0.7, Paint()..color = const Color(0xFFE5532A));
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.ms != ms;
}

/// Green clay bars that show how good the delay is: four under 150 ms,
/// fewer as it grows, none (grey) for no answer.
class ClaySignalBars extends StatelessWidget {
  const ClaySignalBars({super.key, required this.ms, required this.size});

  final int? ms;
  final double size;

  static int level(int? ms) => ms == null || ms <= 0
      ? 0
      : ms < 150
      ? 4
      : ms < 300
      ? 3
      : ms < 600
      ? 2
      : 1;

  @override
  Widget build(BuildContext context) {
    final n = level(ms);
    final color = n >= 3
        ? Clay.green
        : n == 2
        ? Clay.amber
        : Clay.red;
    return SizedBox(
      width: size,
      height: size,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) SizedBox(width: size * 0.07),
            Container(
              width: size * 0.17,
              height: size * (0.32 + 0.22 * i),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * 0.06),
                gradient: Clay.fill(
                  Color.lerp(i < n ? color : Clay.grey, Colors.white, 0.35)!,
                  i < n ? color : Clay.grey.withValues(alpha: 0.6),
                  Color.lerp(i < n ? color : Clay.grey, Colors.black, 0.35)!,
                ),
                boxShadow: [
                  if (i < n)
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: size * 0.12,
                    ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 2,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A country code from a config's name: its flag emoji, a country name in
/// it, or a two-letter code standing on its own; '' when none is found.
String countryCodeFromName(String name) {
  final runes = name.runes.toList();
  for (var i = 0; i + 1 < runes.length; i++) {
    final a = runes[i], b = runes[i + 1];
    if (a >= 0x1F1E6 && a <= 0x1F1FF && b >= 0x1F1E6 && b <= 0x1F1FF) {
      return String.fromCharCodes([a - 0x1F1E6 + 65, b - 0x1F1E6 + 65]);
    }
  }
  final lower = name.toLowerCase();
  String? best;
  var bestLength = 0;
  for (final MapEntry(:key, :value) in countryNames.entries) {
    final v = value.toLowerCase();
    if (v.length > bestLength && v.length > 3 && lower.contains(v)) {
      best = key;
      bestLength = v.length;
    }
  }
  if (best != null) return best;
  for (final m in RegExp(r'(?<![A-Za-z])([A-Z]{2})(?![A-Za-z])').allMatches(
    name,
  )) {
    final code = m.group(1)!;
    if (countryNames.containsKey(code) && code != 'IN' && code != 'IS') {
      return code;
    }
  }
  return '';
}

/// The flag emoji of a two-letter country code.
String flagEmoji(String code) => code.length != 2
    ? '🌐'
    : String.fromCharCodes([
        for (final u in code.toUpperCase().codeUnits) 0x1F1E6 + u - 65,
      ]);

/// Removes flag emoji from a name.
String withoutFlags(String name) => String.fromCharCodes(
  name.runes.where((r) => r < 0x1F1E6 || r > 0x1F1FF),
).trim();

/// A round clay flag: the bundled flag, else the emoji, else a globe.
class ClayFlag extends StatelessWidget {
  const ClayFlag({super.key, required this.code, required this.size});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final lower = code.toLowerCase();
    final Widget flag = code.length == 2 && bundledFlags.contains(lower)
        ? FittedBox(
            fit: BoxFit.cover,
            child: CountryFlag(code: code, width: size * 1.34),
          )
        : code.length == 2 || code == warpPlace || isRecommendedPlace(code)
        ? (code.length == 2
              ? Center(
                  child: Text(
                    flagEmoji(code),
                    style: TextStyle(fontSize: size * 0.72, height: 1),
                  ),
                )
              : FittedBox(
                  fit: BoxFit.cover,
                  child: CountryFlag(code: code, width: size * 1.34),
                ))
        : Center(
            child: Text('🌐', style: TextStyle(fontSize: size * 0.7, height: 1)),
          );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        color: const Color(0xFF2A1A18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.25),
          ],
        ),
      ),
      child: flag,
    );
  }
}

/// The server bar: a gold clay frame around the flag, the country, the
/// place and a drop-down mark, and a button of green signal bars.
class ClayServerBar extends StatelessWidget {
  const ClayServerBar({
    super.key,
    required this.flag,
    required this.title,
    required this.subtitle,
    required this.ms,
    required this.scale,
    required this.onTap,
    this.onSignal,
    this.signalTooltip = '',
  });

  final String flag;
  final String title;
  final String subtitle;
  final int? ms;
  final double scale;
  final VoidCallback? onTap;
  final VoidCallback? onSignal;
  final String signalTooltip;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final h = 66 * s;
    return ClayBox(
      height: h,
      radius: h / 2,
      gradient: Clay.goldFill,
      padding: EdgeInsets.all(6 * s),
      child: Row(
        children: [
          Expanded(
            child: ClayPress(
              onTap: onTap,
              radius: h / 2,
              child: ClayBox(
                radius: h / 2,
                gradient: Clay.chocFill,
                elevation: 0.6,
                padding: EdgeInsetsDirectional.fromSTEB(10 * s, 0, 14 * s, 0),
                child: Row(
                  children: [
                    ClayFlag(code: flag, size: 40 * s),
                    SizedBox(width: 12 * s),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Clay.text(18 * s, weight: FontWeight.w600),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            SizedBox(height: 2 * s),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Clay.text(
                                13 * s,
                                weight: FontWeight.w500,
                                color: Clay.creamMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: 6 * s),
                    CustomPaint(
                      size: Size(16 * s, 12 * s),
                      painter: _TrianglePainter(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(width: 10 * s),
          ClayPress(
            onTap: onSignal ?? onTap,
            tooltip: signalTooltip,
            radius: 18 * s,
            child: ClayBox(
              width: 58 * s,
              height: double.infinity,
              radius: 18 * s,
              gradient: Clay.fill(
                const Color(0xFF3F2B28),
                const Color(0xFF2C1C1A),
                const Color(0xFF1C110F),
              ),
              elevation: 0.6,
              child: Center(child: ClaySignalBars(ms: ms, size: 30 * s)),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(
      path.shift(const Offset(0, 1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawPath(
      path,
      Paint()
        ..strokeJoin = StrokeJoin.round
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF6DDB0), Color(0xFFC79A62)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_TrianglePainter old) => false;
}

/// One of the colored clay tiles at the bottom of the home screen.
class ClayTile extends StatelessWidget {
  const ClayTile({
    super.key,
    required this.label,
    required this.icon,
    required this.light,
    required this.base,
    required this.deep,
    required this.onTap,
    required this.scale,
    this.active = false,
  });

  final String label;
  final IconData icon;
  final Color light;
  final Color base;
  final Color deep;
  final VoidCallback? onTap;
  final double scale;

  /// On (Auto Connect): a gold rim and a glow.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final iconColor = Color.lerp(light, Colors.white, 0.55)!;
    return ClayPress(
      onTap: onTap,
      radius: 24 * s,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.all(active ? 3 * s : 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26 * s),
          gradient: active ? Clay.goldFill : null,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Clay.goldLight.withValues(alpha: 0.55),
                    blurRadius: 16 * s,
                  ),
                ]
              : null,
        ),
        child: ClayBox(
          radius: 24 * s,
          gradient: Clay.fill(light, base, deep),
          padding: EdgeInsets.fromLTRB(4 * s, 6 * s, 4 * s, 6 * s),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 34 * s,
                color: iconColor,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    offset: Offset(0, 2 * s),
                    blurRadius: 3 * s,
                  ),
                ],
              ),
              SizedBox(height: 4 * s),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label.replaceFirst(' ', '\n'),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: Clay.text(15 * s, weight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The dark clay ground behind pages: chocolate with the clay texture.
class ClayBackdrop extends StatelessWidget {
  const ClayBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3A2420), Clay.ground, Color(0xFF241513)],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(child: ClayTexture(opacity: 0.2)),
        child,
      ],
    ),
  );
}

/// The fingerprint texture of plasticine, repeated.
class ClayTexture extends StatelessWidget {
  const ClayTexture({super.key, this.opacity = 0.5});

  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Opacity(
      opacity: opacity,
      child: Image.asset(
        Clay.texture,
        repeat: ImageRepeat.repeat,
        fit: BoxFit.none,
        scale: 1.5,
        errorBuilder: (_, _, _) => const SizedBox(),
      ),
    ),
  );
}

/// What the home screen shows and does, from either engine.
class ClayHomeData {
  const ClayHomeData({
    required this.state,
    required this.statusText,
    required this.onPower,
    this.powerTooltip = '',
    this.powerEnabled = true,
    this.onStatus,
    this.down = 0,
    this.up = 0,
    this.pingMs,
    this.pinging = false,
    this.onPing,
    required this.flag,
    required this.serverTitle,
    this.serverSubtitle = '',
    this.serverMs,
    this.onServer,
    this.autoOn = false,
    this.onAuto,
    this.extras = const [],
  });

  final ShieldState state;
  final String statusText;
  final VoidCallback onPower;
  final String powerTooltip;
  final bool powerEnabled;
  final VoidCallback? onStatus;
  final int down;
  final int up;
  final int? pingMs;
  final bool pinging;
  final VoidCallback? onPing;
  final String flag;
  final String serverTitle;
  final String serverSubtitle;
  final int? serverMs;
  final VoidCallback? onServer;
  final bool autoOn;
  final VoidCallback? onAuto;

  /// Notices and details under the tiles, reached by scrolling.
  final List<Widget> extras;
}

/// The app-wide parts of the home screen: the menu, the bell and the tiles.
class ClayChrome {
  const ClayChrome({
    this.onMenu,
    this.onBell,
    this.bellDot = false,
    this.onServers,
    this.onSplit,
    this.onSettings,
  });

  final VoidCallback? onMenu;
  final VoidCallback? onBell;
  final bool bellDot;
  final VoidCallback? onServers;
  final VoidCallback? onSplit;
  final VoidCallback? onSettings;
}

/// Labels the home screen needs (localized by the caller).
class ClayLabels {
  const ClayLabels({
    required this.menu,
    required this.notifications,
    required this.servers,
    required this.autoConnect,
    required this.splitTunneling,
    required this.settings,
    required this.download,
    required this.upload,
    required this.ping,
  });

  final String menu;
  final String notifications;
  final String servers;
  final String autoConnect;
  final String splitTunneling;
  final String settings;
  final String download;
  final String upload;
  final String ping;
}

/// The claymation home screen: the artwork, with the power button in its
/// clay hollow and the live parts drawn over the clay ground below.
class ClayHomeLayout extends StatelessWidget {
  const ClayHomeLayout({
    super.key,
    required this.data,
    required this.chrome,
    required this.labels,
    this.autofocus = false,
  });

  final ClayHomeData data;
  final ClayChrome chrome;
  final ClayLabels labels;
  final bool autofocus;

  /// The widest the scene is drawn; wider screens show it in the middle.
  static const maxFrame = 560.0;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final h = box.maxHeight.isFinite ? box.maxHeight : 900.0;
          final frame = math.min(w, maxFrame);
          final s = frame / 400;
          final margin = frame * 0.045;

          // Heights of the parts under the button at this scale.
          final pillH = 44 * s;
          final statsH = 50 * s;
          final serverH = 66 * s;
          final tileW = (frame - 2 * margin - 3 * 12 * s) / 4;
          var tilesH = math.min(92 * s, tileW * 1.08);
          const baseGaps = [12.0, 12.0, 14.0, 16.0];
          final below =
              pillH / 2 +
              statsH +
              serverH +
              tilesH +
              baseGaps.fold<double>(0, (a, b) => a + b) * s;
          // The scene grows (cropping its sides a little) to fill a tall
          // screen; never narrower than the frame.
          const centerToPill = (Clay.hollowY / Clay.backgroundAspect) +
              Clay.hollowRadius +
              0.035;
          final wanted = (h - pad.bottom - below) / centerToPill;
          final imageW = wanted.clamp(frame, frame * 1.25);
          final imageH = imageW / Clay.backgroundAspect;
          final imageLeft = (w - imageW) / 2;
          final cx = imageLeft + Clay.hollowX * imageW;
          final cy = Clay.hollowY * imageH;
          final r = Clay.hollowRadius * imageW;
          final pillY = cy + r + 0.035 * imageW;
          // Room left over goes into the gaps, then under the tiles.
          final natural = pillY + below;
          var extra = math.max(0.0, h - pad.bottom - natural);
          // Taller tiles first, up to a little taller than wide.
          final grow = math.min(extra / 3, math.max(0.0, tileW * 1.15 - tilesH));
          tilesH += grow;
          extra -= grow;
          final gaps = [for (final g in baseGaps) g * s];
          for (var i = 0; i < gaps.length; i++) {
            final add = math.min(extra / (gaps.length - i), 30 * s);
            gaps[i] += add;
            extra -= add;
          }
          final statsY = pillY + pillH / 2 + gaps[0];
          final serverY = statsY + statsH + gaps[1];
          final tilesY = serverY + serverH + gaps[2];
          final sceneH = math.max(h, tilesY + tilesH + gaps[3] + pad.bottom);
          final left = (w - frame) / 2 + margin;
          final width = frame - 2 * margin;
          final button = r * 2;

          final scene = SizedBox(
            height: sceneH,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // Wider than the frame: the scene blurred at the sides.
                if (w > imageW)
                  Positioned.fill(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Image.asset(
                        Clay.background,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        color: Colors.black.withValues(alpha: 0.35),
                        colorBlendMode: BlendMode.darken,
                        errorBuilder: (_, _, _) => const SizedBox(),
                      ),
                    ),
                  ),
                Positioned(
                  left: imageLeft,
                  top: 0,
                  width: imageW,
                  height: imageH,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Colors.white, Colors.transparent],
                      stops: [0, 0.94, 1],
                    ).createShader(rect),
                    child: Image.asset(
                      Clay.background,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                  ),
                ),
                // Top corners: the menu and the bell.
                Positioned(
                  left: (w - frame) / 2 + margin * 0.9,
                  top: pad.top + 8 * s,
                  child: ClayIconButton(
                    size: 52 * s,
                    tooltip: labels.menu,
                    onTap: chrome.onMenu,
                    child: ClayMenuIcon(size: 24 * s),
                  ),
                ),
                Positioned(
                  right: (w - frame) / 2 + margin * 0.9,
                  top: pad.top + 8 * s,
                  child: ClayIconButton(
                    size: 52 * s,
                    tooltip: labels.notifications,
                    onTap: chrome.onBell,
                    dot: chrome.bellDot,
                    child: _ClayBell(size: 28 * s),
                  ),
                ),
                // The power button in the clay hollow.
                Positioned(
                  left: cx - button / 2,
                  top: cy - button / 2,
                  width: button,
                  height: button,
                  child: ClayPowerButton(
                    size: button,
                    state: data.state,
                    enabled: data.powerEnabled,
                    tooltip: data.powerTooltip,
                    autofocus: autofocus,
                    onPressed: data.onPower,
                  ),
                ),
                Positioned(
                  left: left,
                  width: width,
                  top: pillY - pillH / 2,
                  height: pillH,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: width * 0.52,
                        maxWidth: width * 0.9,
                      ),
                      child: ClayStatusPill(
                        state: data.state,
                        text: data.statusText,
                        scale: s,
                        onTap: data.onStatus,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: left,
                  width: width,
                  top: statsY,
                  height: statsH,
                  child: ClayStatsBar(
                    down: data.down,
                    up: data.up,
                    pingMs: data.pingMs,
                    pinging: data.pinging,
                    onPing: data.onPing,
                    scale: s,
                    downLabel: labels.download,
                    upLabel: labels.upload,
                    pingLabel: labels.ping,
                  ),
                ),
                Positioned(
                  left: left,
                  width: width,
                  top: serverY,
                  height: serverH,
                  child: ClayServerBar(
                    flag: data.flag,
                    title: data.serverTitle,
                    subtitle: data.serverSubtitle,
                    ms: data.serverMs,
                    scale: s,
                    onTap: data.onServer,
                    onSignal: data.onPing,
                    signalTooltip: labels.ping,
                  ),
                ),
                Positioned(
                  left: left,
                  width: width,
                  top: tilesY,
                  height: tilesH,
                  child: Row(
                    children: [
                      for (final (i, tile) in [
                        ClayTile(
                          label: labels.servers,
                          icon: Icons.language_rounded,
                          light: Clay.purpleLight,
                          base: Clay.purple,
                          deep: Clay.purpleDeep,
                          onTap: chrome.onServers,
                          scale: s,
                        ),
                        ClayTile(
                          label: labels.autoConnect,
                          icon: Icons.verified_user_rounded,
                          light: Clay.tealLight,
                          base: Clay.teal,
                          deep: Clay.tealDeep,
                          onTap: data.onAuto,
                          active: data.autoOn,
                          scale: s,
                        ),
                        ClayTile(
                          label: labels.splitTunneling,
                          icon: Icons.call_split_rounded,
                          light: Clay.orangeLight,
                          base: Clay.orange,
                          deep: Clay.orangeDeep,
                          onTap: chrome.onSplit,
                          scale: s,
                        ),
                        ClayTile(
                          label: labels.settings,
                          icon: Icons.settings_rounded,
                          light: Clay.purpleLight,
                          base: Clay.purple,
                          deep: Clay.purpleDeep,
                          onTap: chrome.onSettings,
                          scale: s,
                        ),
                      ].indexed) ...[
                        if (i > 0) SizedBox(width: 12 * s),
                        Expanded(child: tile),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
          return ColoredBox(
            color: Clay.ground,
            child: Stack(
              children: [
                const Positioned.fill(child: ClayTexture(opacity: 0.18)),
                SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      scene,
                      if (data.extras.isNotEmpty)
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: width),
                            child: Padding(
                              padding: EdgeInsets.only(
                                bottom: 20 + pad.bottom,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: data.extras,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A cream clay bell.
class _ClayBell extends StatelessWidget {
  const _ClayBell({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (rect) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFE9B8), Color(0xFFE9B96A), Color(0xFFB98235)],
    ).createShader(rect),
    child: Icon(
      Icons.notifications_rounded,
      size: size,
      shadows: const [
        Shadow(color: Colors.black54, offset: Offset(0, 2), blurRadius: 3),
      ],
    ),
  );
}

/// A drawer in dark clay with a gold rim.
class ClayDrawer extends StatelessWidget {
  const ClayDrawer({
    super.key,
    required this.title,
    required this.items,
  });

  final String title;

  /// Each entry: icon, label and what it opens; null draws a divider.
  final List<(IconData, String, VoidCallback)?> items;

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    child: Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF452D28), Clay.choc, Clay.chocDeep],
        ),
        border: const BorderDirectional(
          end: BorderSide(color: Clay.gold, width: 5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: ClayTexture(opacity: 0.35)),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              children: [
                Row(
                  children: [
                    const AppLogo(size: 44),
                    const SizedBox(width: 12),
                    Expanded(child: ClayTitle(title: title, size: 24)),
                  ],
                ),
                const SizedBox(height: 18),
                for (final item in items)
                  if (item == null)
                    Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: Colors.black.withValues(alpha: 0.35),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ClayPress(
                        onTap: item.$3,
                        radius: 18,
                        child: ClayBox(
                          radius: 18,
                          gradient: Clay.fill(
                            const Color(0xFF4E3531),
                            const Color(0xFF3A2622),
                            const Color(0xFF2A1A17),
                          ),
                          elevation: 0.6,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(item.$1, color: Clay.goldLight, size: 24),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  item.$2,
                                  style: Clay.text(16.5, weight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Ali Access Max": cream words with the last one in gold.
class ClayTitle extends StatelessWidget {
  const ClayTitle({super.key, required this.title, this.size = 22});

  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = title.split(' ');
    final last = words.length > 1 ? words.removeLast() : '';
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: words.join(' ')),
          if (last.isNotEmpty)
            TextSpan(
              text: ' $last',
              style: const TextStyle(color: Clay.gold),
            ),
        ],
      ),
      maxLines: 2,
      style: Clay.text(size, weight: FontWeight.w700),
    );
  }
}
