import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'brand.dart';

/// What the shield shows.
enum ShieldState { off, connecting, connected, error }

/// The connect button: the Ali Access shield with the globe, its orbit and
/// the padlock in the middle, drawn to match the logo. Off, the padlock is
/// open and the gold dim, breathing gently; connecting, a light travels the
/// orbit around the globe; connected, the padlock closes and the gold, the
/// orbit and the Wi-Fi arcs light up.
class ShieldButton extends StatefulWidget {
  const ShieldButton({
    super.key,
    required this.state,
    required this.onPressed,
    this.size = 220,
    this.tooltip = '',
    this.autofocus = false,
    this.enabled = true,
  });

  final ShieldState state;
  final VoidCallback onPressed;

  /// The shield's width; it is a little taller than wide.
  final double size;
  final String tooltip;
  final bool autofocus;
  final bool enabled;

  @override
  State<ShieldButton> createState() => _ShieldButtonState();
}

class _ShieldButtonState extends State<ShieldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  bool get _moving =>
      widget.state == ShieldState.off || widget.state == ShieldState.connecting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ShieldButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Animates only while off (the breath) or connecting (the orbit), and
  /// not at all with the system's animations off: connected, the shield
  /// stands still and costs nothing.
  void _sync() {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_moving && !still) {
      if (!_clock.isAnimating) _clock.repeat();
    } else if (_clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.size;
    final h = w * _ShieldPainter.aspect;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: SizedBox(
          width: w * 1.25,
          height: h * 1.12,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              autofocus: widget.autofocus,
              customBorder: const CircleBorder(),
              splashColor: Brand.gold.withValues(alpha: 0.12),
              highlightColor: Brand.gold.withValues(alpha: 0.06),
              onTap: widget.enabled ? widget.onPressed : null,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ShieldPainter(clock: _clock, state: widget.state),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  _ShieldPainter({required this.clock, required this.state})
    : super(repaint: clock);

  /// Height over width.
  static const aspect = 1.16;

  final Animation<double> clock;
  final ShieldState state;

  bool get _on => state == ShieldState.connected;
  bool get _connecting => state == ShieldState.connecting;

  /// The shield's outline in a box [w] wide, starting at [o].
  static Path shield(Offset o, double w) {
    Offset p(double x, double y) => o + Offset(x * w, y * w);
    final a = p(0.5, 0.0);
    final path = Path()..moveTo(a.dx, a.dy);
    void cubic(Offset c1, Offset c2, Offset e) =>
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    void line(Offset e) => path.lineTo(e.dx, e.dy);
    cubic(p(0.62, 0.09), p(0.80, 0.13), p(0.97, 0.14));
    line(p(0.97, 0.56));
    cubic(p(0.97, 0.86), p(0.76, 1.03), p(0.5, aspect));
    cubic(p(0.24, 1.03), p(0.03, 0.86), p(0.03, 0.56));
    line(p(0.03, 0.14));
    cubic(p(0.20, 0.13), p(0.38, 0.09), a);
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final w = size.width / 1.25;
    final h = w * aspect;
    final o = Offset((size.width - w) / 2, (size.height - h) / 2);
    Offset p(double x, double y) => o + Offset(x * w, y * w);

    // Off: a slow breath of the glow. Connected: full gold.
    final breath = state == ShieldState.off
        ? 0.5 - 0.5 * math.cos(2 * math.pi * t)
        : 1.0;
    final strength = switch (state) {
      ShieldState.connected => 1.0,
      ShieldState.connecting => 0.75,
      ShieldState.error => 0.35,
      ShieldState.off => 0.22,
    };
    final outline = shield(o, w);

    // The glow behind the shield.
    final glowAlpha = switch (state) {
      ShieldState.connected => 0.55,
      ShieldState.connecting => 0.32,
      ShieldState.error => 0.30,
      ShieldState.off => 0.06 + 0.14 * breath,
    };
    canvas.drawPath(
      outline,
      Paint()
        ..color = (state == ShieldState.error ? Brand.error : Brand.gold)
            .withValues(alpha: glowAlpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.09),
    );

    // The metallic rim.
    final bounds = Rect.fromLTWH(o.dx, o.dy, w, h);
    canvas.drawPath(
      outline,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _dim(Brand.goldLight, strength),
            _dim(Brand.gold, strength),
            _dim(Brand.goldDark, strength),
            _dim(Brand.gold, strength),
          ],
          stops: const [0, 0.35, 0.7, 1],
        ).createShader(bounds),
    );
    // The black face inside the rim.
    final inset = w * 0.075;
    final face = shield(o + Offset(inset, inset * 1.25), w - 2 * inset);
    canvas.drawPath(
      face,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.3),
          radius: 0.9,
          colors: const [
            Color(0xFF221D12),
            Color(0xFF0A0A0A),
            Color(0xFF020202),
          ],
          stops: const [0, 0.6, 1],
        ).createShader(bounds),
    );
    canvas.drawPath(
      face,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.006)
        ..color = Brand.goldLight.withValues(alpha: 0.25 + 0.35 * strength),
    );

    // The globe.
    final globe = p(0.5, 0.47);
    final radius = w * 0.27;
    final globeRect = Rect.fromCircle(center: globe, radius: radius);
    canvas.drawCircle(
      globe,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [
            Color.lerp(
              const Color(0xFF2B2310),
              Brand.goldDark,
              0.25 * strength,
            )!,
            const Color(0xFF0B0A07),
          ],
        ).createShader(globeRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(globeRect));
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, w * 0.004)
      ..color = Brand.gold.withValues(alpha: 0.18 + 0.3 * strength);
    for (final k in [0.25, 0.55, 0.85]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: globe,
          width: 2 * radius * k,
          height: 2 * radius,
        ),
        grid,
      );
    }
    for (final y in [-0.6, -0.3, 0.0, 0.3, 0.6]) {
      final dy = radius * y;
      final half = math.sqrt(math.max(0, radius * radius - dy * dy));
      canvas.drawLine(
        globe + Offset(-half, dy),
        globe + Offset(half, dy),
        grid,
      );
    }
    // A few land dots in gold, lit when connected.
    final dots = Paint()
      ..color = Brand.gold.withValues(alpha: 0.15 + 0.4 * strength);
    final rnd = math.Random(7);
    for (var i = 0; i < 70; i++) {
      final a = rnd.nextDouble() * 2 * math.pi;
      final r = math.sqrt(rnd.nextDouble()) * radius * 0.95;
      final d = globe + Offset(math.cos(a) * r, math.sin(a) * r * 0.9);
      if ((d.dx - globe.dx) * (d.dy - globe.dy) > 0 && i.isEven) continue;
      canvas.drawCircle(d, w * 0.005, dots);
    }
    canvas.restore();
    canvas.drawCircle(
      globe,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.007)
        ..color = Brand.gold.withValues(alpha: 0.35 + 0.4 * strength),
    );

    // The orbit: a tilted ring around the globe.
    canvas.save();
    canvas.translate(globe.dx, globe.dy);
    canvas.rotate(-0.26);
    final orbit = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.86,
      height: w * 0.25,
    );
    canvas.drawOval(
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.007)
        ..color = Brand.goldLight.withValues(
          alpha: _on ? 0.85 : 0.2 + 0.25 * strength,
        ),
    );
    if (_connecting || _on) {
      // The travelling light (connecting), or lights resting on the ring.
      final heads = _connecting ? [t, t + 0.5] : [0.08, 0.42, 0.63];
      for (final head in heads) {
        final a = 2 * math.pi * head;
        final d = Offset(
          math.cos(a) * orbit.width / 2,
          math.sin(a) * orbit.height / 2,
        );
        canvas.drawCircle(
          d,
          w * 0.03,
          Paint()
            ..color = Brand.goldLight.withValues(alpha: 0.5)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.02),
        );
        canvas.drawCircle(
          d,
          w * 0.013,
          Paint()..color = const Color(0xFFFFF6D0),
        );
      }
      if (_connecting) {
        // A bright arc behind the light.
        final sweep = math.pi * 0.7;
        final head = 2 * math.pi * t;
        canvas.drawArc(
          orbit,
          head - sweep,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(1.5, w * 0.012)
            ..shader = SweepGradient(
              startAngle: 0,
              endAngle: sweep,
              colors: [
                Brand.goldLight.withValues(alpha: 0),
                Brand.goldLight.withValues(alpha: 0.95),
              ],
              transform: GradientRotation(head - sweep),
            ).createShader(orbit),
        );
      }
    }
    canvas.restore();

    // The padlock: closed when connected, open otherwise.
    _padlock(canvas, p(0.5, 0.5), w, strength);

    // The Wi-Fi arcs at the bottom.
    final wifi = p(0.5, 0.97);
    for (var i = 0; i < 3; i++) {
      final lit = switch (state) {
        ShieldState.connected => 1.0,
        ShieldState.connecting => ((t * 3).floor() % 3) >= i ? 0.9 : 0.25,
        ShieldState.error => 0.2,
        ShieldState.off => 0.18 + 0.1 * breath,
      };
      final r = w * (0.06 + 0.045 * i);
      final rect = Rect.fromCircle(center: wifi, radius: r);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.022
        ..color = Brand.goldLight.withValues(alpha: lit);
      if (_on) {
        canvas.drawArc(
          rect,
          -math.pi * 0.75,
          math.pi * 0.5,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.04
            ..color = Brand.gold.withValues(alpha: 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.02),
        );
      }
      canvas.drawArc(rect, -math.pi * 0.75, math.pi * 0.5, false, paint);
    }
    canvas.drawCircle(
      wifi + Offset(0, -w * 0.005),
      w * 0.02,
      Paint()
        ..color = Brand.goldLight.withValues(
          alpha: _on ? 1 : (_connecting ? 0.8 : 0.3),
        ),
    );
  }

  void _padlock(Canvas canvas, Offset c, double w, double strength) {
    final bodyW = w * 0.25;
    final bodyH = w * 0.19;
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: c + Offset(0, bodyH * 0.35),
        width: bodyW,
        height: bodyH,
      ),
      Radius.circular(w * 0.03),
    );
    final gold = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        _dim(Brand.goldLight, strength),
        _dim(Brand.gold, strength),
        _dim(Brand.goldDark, strength),
      ],
    ).createShader(body.outerRect.inflate(w * 0.1));
    // The shackle: closed, both legs in the body; open, lifted with its
    // right leg out.
    final open = !_on;
    final lift = open ? w * 0.07 : 0.0;
    final shackleW = bodyW * 0.64;
    final top = body.top - w * 0.12 - lift;
    final legBottom = body.top + w * 0.01;
    final stroke = w * 0.038;
    final shackle = Path()
      ..moveTo(c.dx - shackleW / 2, legBottom - (open ? lift * 0.2 : 0))
      ..lineTo(c.dx - shackleW / 2, top + shackleW / 2)
      ..arcToPoint(
        Offset(c.dx + shackleW / 2, top + shackleW / 2),
        radius: Radius.circular(shackleW / 2),
      )
      ..lineTo(
        c.dx + shackleW / 2,
        open ? top + shackleW / 2 + w * 0.03 : legBottom,
      );
    if (_on) {
      canvas.drawRRect(
        body.inflate(w * 0.02),
        Paint()
          ..color = Brand.gold.withValues(alpha: 0.6)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05),
      );
    }
    canvas.drawPath(
      shackle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = gold,
    );
    canvas.drawRRect(body, Paint()..shader = gold);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.005)
        ..color = Brand.goldLight.withValues(alpha: 0.6 * strength),
    );
    // The keyhole.
    final hole = body.center + Offset(0, -bodyH * 0.1);
    final key = Paint()..color = const Color(0xFF0A0804);
    canvas.drawCircle(hole, w * 0.022, key);
    canvas.drawPath(
      Path()
        ..moveTo(hole.dx - w * 0.012, hole.dy)
        ..lineTo(hole.dx + w * 0.012, hole.dy)
        ..lineTo(hole.dx + w * 0.02, hole.dy + bodyH * 0.38)
        ..lineTo(hole.dx - w * 0.02, hole.dy + bodyH * 0.38)
        ..close(),
      key,
    );
  }

  static Color _dim(Color c, double strength) =>
      Color.lerp(const Color(0xFF3A3020), c, 0.45 + 0.55 * strength)!;

  @override
  bool shouldRepaint(_ShieldPainter old) => old.state != state;
}
