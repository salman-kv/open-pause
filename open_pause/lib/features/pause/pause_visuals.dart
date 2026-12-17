import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/theme/palette.dart';

/// How the pause screen looks and feels. Mirrors the "Motion & feel" and "Layout" settings.
class PauseOptions {
  const PauseOptions({
    this.layout = 'card',
    this.showStats = true,
    this.breathPace = 'balanced',
    this.haptics = true,
    this.reduceMotion = false,
  });

  factory PauseOptions.fromConfig(PauseConfig? c) => c == null
      ? const PauseOptions()
      : PauseOptions(
          layout: c.pauseLayout,
          showStats: c.showStats,
          breathPace: c.breathPace,
          haptics: c.haptics,
          reduceMotion: c.reduceMotion,
        );

  /// 'card' (centred dark card) or 'full' (whole screen).
  final String layout;
  final bool showStats;

  /// 'balanced' (4 s in, 4 s out), 'calm' (4 in, 6 out) or 'deep' (5 in, 5 out).
  final String breathPace;
  final bool haptics;

  /// Static visuals: nothing animates continuously.
  final bool reduceMotion;

  bool get isCard => layout != 'full';

  /// Milliseconds breathing in and out.
  (int, int) get pace => switch (breathPace) {
    'calm' => (4000, 6000),
    'deep' => (5000, 5000),
    _ => (4000, 4000),
  };

  PauseOptions copyWith({bool? reduceMotion}) => PauseOptions(
    layout: layout,
    showStats: showStats,
    breathPace: breathPace,
    haptics: haptics,
    reduceMotion: reduceMotion ?? this.reduceMotion,
  );
}

/// Hands the palette and options down to the pause widgets.
class PauseScope extends InheritedWidget {
  const PauseScope({
    super.key,
    required this.palette,
    required this.options,
    required super.child,
  });
  final PausePalette palette;
  final PauseOptions options;

  static PauseScope of(BuildContext c) {
    final s = c.dependOnInheritedWidgetOfExactType<PauseScope>();
    assert(s != null, 'PauseScope missing above this widget');
    return s ??
        const PauseScope(
          palette: PausePalette.mindful,
          options: PauseOptions(),
          child: SizedBox.shrink(),
        );
  }

  @override
  bool updateShouldNotify(PauseScope old) =>
      old.palette != palette || old.options != options;
}

Color _a(Color c, double a) => c.withValues(alpha: a.clamp(0.0, 1.0));

Color darken(Color c, double f) => Color.fromARGB(
  255,
  (c.r * 255 * (1 - f)).round(),
  (c.g * 255 * (1 - f)).round(),
  (c.b * 255 * (1 - f)).round(),
);

/// A smooth 0 -> 1 with a gentle start and end.
double easeInOut(double p) => (1 - math.cos(math.pi * p.clamp(0.0, 1.0))) / 2;

/// A radial glow that fades out smoothly, filling [radius] around [center].
Shader _glow(Color c, double a, Offset center, double radius) => RadialGradient(
  colors: [_a(c, a), _a(c, a * 0.4), _a(c, 0)],
  stops: const [0, 0.45, 1],
).createShader(Rect.fromCircle(center: center, radius: radius));

/// Calls [builder] with the seconds since it started, on every frame while [running].
/// While not running, [builder] is called once with 0 (a still frame).
class ClockBuilder extends StatefulWidget {
  const ClockBuilder({
    super.key,
    required this.running,
    required this.builder,
    this.onFrame,
  });
  final bool running;
  final Widget Function(BuildContext context, double seconds) builder;
  final void Function(double seconds)? onFrame;

  @override
  State<ClockBuilder> createState() => _ClockBuilderState();
}

class _ClockBuilderState extends State<ClockBuilder>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _s = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      _s = d.inMicroseconds / 1e6;
      widget.onFrame?.call(_s);
      if (mounted) setState(() {});
    });
    if (widget.running) _ticker.start();
  }

  @override
  void didUpdateWidget(ClockBuilder old) {
    super.didUpdateWidget(old);
    if (widget.running && !_ticker.isActive) _ticker.start();
    if (!widget.running && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _s);
}

/// Fades and slides its child up once, after [delayMs]. No timers: one controller, one Interval.
class Enter extends StatefulWidget {
  const Enter({
    super.key,
    this.delayMs = 0,
    this.rise = 16,
    required this.child,
  });
  final int delayMs;
  final double rise;
  final Widget child;

  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  late Animation<double> _a;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final total = widget.delayMs + 420;
    final c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _a = CurvedAnimation(
      parent: c,
      curve: Interval(widget.delayMs / total, 1, curve: Curves.easeOutCubic),
    );
    if (PauseScope.of(context).options.reduceMotion) {
      c.value = 1;
    } else {
      c.forward();
    }
    _c = c;
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    child: widget.child,
    builder: (_, child) => Opacity(
      opacity: _a.value,
      child: Transform.translate(
        offset: Offset(0, widget.rise * (1 - _a.value)),
        child: child,
      ),
    ),
  );
}

void _haptic(BuildContext c, {bool strong = false, bool soft = false}) {
  if (!PauseScope.of(c).options.haptics) return;
  if (strong) {
    HapticFeedback.heavyImpact();
  } else if (soft) {
    HapticFeedback.selectionClick();
  } else {
    HapticFeedback.mediumImpact();
  }
}

// ---------------------------------------------------------------------------------------------
// Painters

/// Slow drifting glows of the accent colour behind the whole pause screen.
class AmbientPainter extends CustomPainter {
  AmbientPainter(this.seconds, this.accent);
  final double seconds;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final a = (seconds / 40 % 1) * 2 * math.pi;
    void blob(double cx, double cy, double r, double alpha) {
      final c = Offset(cx, cy);
      canvas.drawCircle(c, r, Paint()..shader = _glow(accent, alpha, c, r));
    }

    blob(
      w * (0.28 + 0.12 * math.sin(a)),
      h * (0.24 + 0.07 * math.cos(2 * a)),
      w * 0.95,
      0.30,
    );
    blob(
      w * (0.80 + 0.10 * math.cos(a)),
      h * (0.58 + 0.09 * math.sin(a)),
      w * 1.05,
      0.20,
    );
    blob(
      w * (0.40 + 0.14 * math.sin(2 * a)),
      h * (0.95 + 0.04 * math.cos(a)),
      w * 0.90,
      0.16,
    );
  }

  @override
  bool shouldRepaint(AmbientPainter old) =>
      old.seconds != seconds || old.accent != accent;
}

/// The breathing orb: a glowing sphere that swells and settles, with soft ripples.
class OrbPainter extends CustomPainter {
  OrbPainter({
    required this.breath,
    required this.time,
    required this.accent,
    required this.ripples,
  });
  final double breath; // 0 = out, 1 = in
  final double time;
  final Color accent;
  final bool ripples;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final base = math.min(size.width, size.height) / 3.4;
    final r = base * (0.52 + 0.48 * breath);
    canvas.drawCircle(
      c,
      r * 2,
      Paint()..shader = _glow(accent, 0.55, c, r * 2),
    );
    if (ripples) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (var i = 0; i < 3; i++) {
        final q = ((time * 0.2) + i / 3) % 1;
        ring.color = _a(lighten(accent, 0.3), (1 - q) * (1 - q) * 0.4);
        canvas.drawCircle(c, r * (1.04 + 0.6 * q), ring);
      }
    }
    final core = RadialGradient(
      center: const Alignment(-0.28, -0.4),
      radius: 1.15,
      colors: [lighten(accent, 0.6), accent, darken(accent, 0.4)],
      stops: const [0, 0.6, 1],
    ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, Paint()..shader = core);
    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x46FFFFFF),
    );
  }

  @override
  bool shouldRepaint(OrbPainter old) =>
      old.breath != breath ||
      old.time != time ||
      old.accent != accent ||
      old.ripples != ripples;
}

/// Box breathing: a light travels round a rounded square (one side per phase) while a soft
/// square inside swells on the way in and settles on the way out.
class BoxPainter extends CustomPainter {
  BoxPainter({required this.t, required this.accent});
  final double t; // seconds into the 16 s cycle
  final Color accent;

  static double breathAt(double sec) {
    final p = (sec / 4).floor().clamp(0, 3);
    final into = (sec - p * 4) / 4;
    return switch (p) {
      0 => easeInOut(into),
      1 => 1.0,
      2 => 1 - easeInOut(into),
      _ => 0.0,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height) * 0.82;
    final corner = side * 0.2;
    final l = (size.width - side) / 2, tp = (size.height - side) / 2;
    final r = l + side, b = tp + side;
    final cx = size.width / 2, cy = size.height / 2;
    final c = corner;
    Rect oval(double x, double y) => Rect.fromLTWH(x, y, 2 * c, 2 * c);
    final path = Path()
      ..moveTo(l + c, tp)
      ..lineTo(r - c, tp)
      ..arcTo(oval(r - 2 * c, tp), -math.pi / 2, math.pi / 2, false)
      ..lineTo(r, b - c)
      ..arcTo(oval(r - 2 * c, b - 2 * c), 0, math.pi / 2, false)
      ..lineTo(l + c, b)
      ..arcTo(oval(l, b - 2 * c), math.pi / 2, math.pi / 2, false)
      ..lineTo(l, tp + c)
      ..arcTo(oval(l, tp), math.pi, math.pi / 2, false)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0x2EFFFFFF),
    );

    final bth = breathAt(t);
    final half = side / 2 * (0.40 + 0.46 * bth);
    final rad = corner * (0.40 + 0.46 * bth) * 0.9;
    final inner = RRect.fromLTRBR(
      cx - half,
      cy - half,
      cx + half,
      cy + half,
      Radius.circular(rad),
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_a(lighten(accent, 0.35), 0.95), _a(accent, 0.85)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    final metric = path.computeMetrics().first;
    final len = metric.length;
    final d = (t / 16).clamp(0.0, 1.0) * len;
    final trailLen = len * 0.24;
    final trail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    void seg(double a0, double a1) {
      if (a1 <= 0) {
        seg(a0 + len, a1 + len);
      } else if (a0 < 0) {
        canvas.drawPath(metric.extractPath(a0 + len, len), trail);
        canvas.drawPath(metric.extractPath(0, a1), trail);
      } else {
        canvas.drawPath(metric.extractPath(a0, a1), trail);
      }
    }

    for (var k = 0; k < 3; k++) {
      trail.color = _a(lighten(accent, 0.35), 0.85 - 0.3 * k);
      seg(d - trailLen * (k + 1) / 3, d - trailLen * k / 3);
    }
    final head = metric.getTangentForOffset(d)?.position ?? Offset(l, tp);
    canvas.drawCircle(head, 26, Paint()..shader = _glow(accent, 0.8, head, 26));
    canvas.drawCircle(head, 6, Paint()..color = lighten(accent, 0.75));
  }

  @override
  bool shouldRepaint(BoxPainter old) => old.t != t || old.accent != accent;
}

/// A thin progress ring with a soft glow inside (quiet countdown).
class RingPainter extends CustomPainter {
  RingPainter({
    required this.progress,
    required this.time,
    required this.accent,
  });
  final double progress; // 1 = full, 0 = empty
  final double time;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const sw = 6.0;
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - sw * 1.5;
    if (r <= 0) return;
    final breathe = 1 + 0.035 * math.sin(time * 1.6);
    final gr = r * 1.15 * breathe;
    canvas.drawCircle(c, gr, Paint()..shader = _glow(accent, 0.4, c, gr));
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..color = const Color(0x22FFFFFF),
    );
    final p = progress.clamp(0.0, 1.0);
    if (p > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * p,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [accent, lighten(accent, 0.55)],
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(rect),
      );
      final ang = -math.pi / 2 + 2 * math.pi * p;
      canvas.drawCircle(
        c + Offset(math.cos(ang), math.sin(ang)) * r,
        sw * 0.8,
        Paint()..color = lighten(accent, 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.progress != progress || old.time != time || old.accent != accent;
}

/// Rings drifting outward from the centre, like looking down a long, calm tunnel.
class RipplePainter extends CustomPainter {
  RipplePainter({
    required this.time,
    required this.accent,
    required this.moving,
  });
  final double time;
  final Color accent;
  final bool moving;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = math.min(size.width, size.height) / 2;
    canvas.drawCircle(
      c,
      maxR * 0.55,
      Paint()..shader = _glow(accent, 0.45, c, maxR * 0.55),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const n = 4;
    for (var i = 0; i < n; i++) {
      final q = moving ? ((time / 7) + i / n) % 1 : (i + 0.5) / n;
      ring.color = _a(lighten(accent, 0.25), math.sin(math.pi * q) * 0.55);
      canvas.drawCircle(c, maxR * (0.18 + 0.82 * q), ring);
    }
  }

  @override
  bool shouldRepaint(RipplePainter old) =>
      old.time != time || old.accent != accent || old.moving != moving;
}

/// A row of dots, one per open today; they pop in one by one.
class DotsPainter extends CustomPainter {
  DotsPainter({required this.count, required this.shown, required this.accent});
  final int count;
  final double shown;
  final Color accent;

  static const max = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.min(count, max);
    if (n <= 0) return;
    const d = 10.0, gap = 8.0;
    final total = n * d + (n - 1) * gap;
    var x = (size.width - total) / 2 + d / 2;
    final cy = size.height / 2;
    for (var i = 0; i < n; i++) {
      final s = (shown - i).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(x, cy),
        d / 2,
        Paint()..color = _a(Colors.white, 0.15),
      );
      if (s > 0) {
        canvas.drawCircle(
          Offset(x, cy),
          d / 2 * (0.4 + 0.6 * s),
          Paint()..color = _a(lighten(accent, 0.2), s),
        );
      }
      x += d + gap;
    }
  }

  @override
  bool shouldRepaint(DotsPainter old) =>
      old.count != count || old.shown != shown || old.accent != accent;
}

/// The hold-to-continue ring.
class HoldPainter extends CustomPainter {
  HoldPainter({
    required this.progress,
    required this.pressed,
    required this.time,
    required this.doneAge,
    required this.accent,
    required this.idlePulse,
  });
  final double progress;
  final bool pressed;
  final double time;
  final double doneAge; // seconds since done, -1 while not done
  final Color accent;
  final bool idlePulse;

  @override
  void paint(Canvas canvas, Size size) {
    const sw = 10.0;
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - sw * 1.6;
    if (r <= 0) return;
    final done = doneAge >= 0;
    final p = done ? 1.0 : progress.clamp(0.0, 1.0);
    final pulse = idlePulse && !pressed && !done
        ? 1 + 0.06 * math.sin(time * 2.2)
        : 1.0;
    final gr = r * (1.25 + 0.25 * p) * pulse;
    canvas.drawCircle(c, gr, Paint()..shader = _glow(accent, 0.5, c, gr));
    canvas.drawCircle(
      c,
      r * (0.70 + 0.20 * p),
      Paint()..color = _a(accent, 0.12 + 0.5 * p),
    );
    final ripple = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (pressed && !done) {
      for (var i = 0; i < 2; i++) {
        final q = ((time * 0.9) + i * 0.5) % 1;
        ripple.color = _a(lighten(accent, 0.3), (1 - q) * 0.35);
        canvas.drawCircle(c, r * (1.02 + 0.3 * q), ripple);
      }
    }
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..color = const Color(0x28FFFFFF),
    );
    if (p > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * p,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [accent, lighten(accent, 0.55)],
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(rect),
      );
    }
    if (done) {
      final q = (doneAge / 0.7).clamp(0.0, 1.0);
      if (q < 1) {
        ripple.color = _a(Colors.white, (1 - q) * 0.8);
        canvas.drawCircle(c, r * (1 + 0.65 * q), ripple);
      }
      final k = (doneAge / 0.45).clamp(0.0, 1.0);
      final a = c + Offset(-r * 0.30, r * 0.02);
      final b = c + Offset(-r * 0.07, r * 0.26);
      final e = c + Offset(r * 0.32, -r * 0.22);
      final path = Path()..moveTo(a.dx, a.dy);
      if (k < 0.4) {
        path.lineTo(
          a.dx + (b.dx - a.dx) * (k / 0.4),
          a.dy + (b.dy - a.dy) * (k / 0.4),
        );
      } else {
        final f = (k - 0.4) / 0.6;
        path
          ..lineTo(b.dx, b.dy)
          ..lineTo(b.dx + (e.dx - b.dx) * f, b.dy + (e.dy - b.dy) * f);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(HoldPainter old) => true;
}

// ---------------------------------------------------------------------------------------------
// Style visuals

/// The big countdown number. Pulses softly every time it changes.
class PauseNumber extends StatelessWidget {
  const PauseNumber(this.n, {super.key, this.size = 48});
  final int n;
  final double size;

  @override
  Widget build(BuildContext context) {
    final reduce = PauseScope.of(context).options.reduceMotion;
    Widget text(double o) => Opacity(
      opacity: o,
      child: Text(
        n > 0 ? '$n' : '',
        key: const Key('pauseNumber'),
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (reduce) return text(1);
    return TweenAnimationBuilder<double>(
      key: ValueKey(n),
      tween: Tween(begin: 0.4, end: 1),
      duration: const Duration(milliseconds: 350),
      builder: (_, v, _) => text(v),
    );
  }
}

class BreathingVisual extends StatefulWidget {
  const BreathingVisual({
    super.key,
    required this.remaining,
    required this.total,
  });
  final int remaining;
  final int total;

  @override
  State<BreathingVisual> createState() => _BreathingVisualState();
}

class _BreathingVisualState extends State<BreathingVisual> {
  bool _lastInhale = true;

  @override
  Widget build(BuildContext context) {
    final remaining = widget.remaining, total = widget.total;
    final scope = PauseScope.of(context);
    final o = scope.options;
    final (inMs, outMs) = o.pace;
    final cycle = inMs + outMs;
    return ClockBuilder(
      running: !o.reduceMotion,
      onFrame: (s) {
        final inh = (s * 1000) % cycle < inMs;
        if (inh != _lastInhale) {
          _lastInhale = inh;
          _haptic(context, soft: true);
        }
      },
      builder: (context, secs) {
        double breath;
        bool inhale;
        if (o.reduceMotion) {
          final elapsed = math.max(0, total - remaining);
          inhale = (elapsed * 1000) % cycle < inMs;
          breath = 0.78;
        } else {
          final t = (secs * 1000) % cycle;
          inhale = t < inMs;
          breath = inhale
              ? easeInOut(t / inMs)
              : 1 - easeInOut((t - inMs) / outMs);
        }
        return BlobsVisual(
          breath: breath,
          label: inhale ? 'Breathe in' : 'Breathe out',
        );
      },
    );
  }
}

/// In 4 s, hold 4 s, out 4 s, hold 4 s.
class BoxVisual extends StatefulWidget {
  const BoxVisual({super.key, required this.remaining, required this.total});
  final int remaining;
  final int total;

  static const names = ['Breathe in', 'Hold', 'Breathe out', 'Hold'];

  @override
  State<BoxVisual> createState() => _BoxVisualState();
}

class _BoxVisualState extends State<BoxVisual> {
  int _lastPhase = 0;

  @override
  Widget build(BuildContext context) {
    final remaining = widget.remaining, total = widget.total;
    final names = BoxVisual.names;
    final scope = PauseScope.of(context);
    final o = scope.options;
    return ClockBuilder(
      running: !o.reduceMotion,
      onFrame: (s) {
        final p = ((s % 16) / 4).floor().clamp(0, 3);
        if (p != _lastPhase) {
          _lastPhase = p;
          _haptic(context, soft: true);
        }
      },
      builder: (context, secs) {
        final t = o.reduceMotion
            ? math.max(0, total - remaining) % 16 * 1.0
            : secs % 16;
        final p = (t / 4).floor().clamp(0, 3);
        // Rise during "in", stay up on the first hold, sink during "out", stay down on the second.
        final breath = t < 4
            ? easeInOut(t / 4)
            : t < 8
            ? 1.0
            : t < 12
            ? 1 - easeInOut((t - 8) / 4)
            : 0.0;
        return BlobsVisual(
          breath: o.reduceMotion ? (t < 8 ? 0.8 : 0.2) : breath,
          label: names[p],
          labelKey: const Key('boxPhase'),
        );
      },
    );
  }
}

/// A thin ring that empties around the countdown number.
class QuietVisual extends StatelessWidget {
  const QuietVisual({super.key, required this.remaining, required this.total});
  final int remaining;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    final o = scope.options;
    return ClockBuilder(
      running: !o.reduceMotion,
      builder: (context, secs) {
        final progress = total <= 0
            ? 0.0
            : o.reduceMotion
            ? remaining / total
            : (1 - secs / total).clamp(0.0, 1.0);
        return SizedBox(
          height: 260,
          width: double.infinity,
          child: Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: RingPainter(
                        progress: progress,
                        time: secs,
                        accent: scope.palette.accent,
                      ),
                    ),
                  ),
                  PauseNumber(remaining, size: 56),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "Look at something far away" for 20 seconds, with rings drifting outward.
class LookAwayVisual extends StatelessWidget {
  const LookAwayVisual({
    super.key,
    required this.remaining,
    required this.total,
  });
  final int remaining;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    final o = scope.options;
    return ClockBuilder(
      running: !o.reduceMotion,
      builder: (context, secs) => SizedBox(
        height: 260,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: RipplePainter(
                  time: secs,
                  accent: scope.palette.accent,
                  moving: !o.reduceMotion,
                ),
              ),
            ),
            PauseNumber(remaining, size: 52),
            const Align(
              alignment: Alignment(0, 0.9),
              child: Text(
                'Look at something far away',
                key: Key('lookAwayHint'),
                style: TextStyle(color: Color(0xBFFFFFFF), fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class IntentChoices extends StatelessWidget {
  const IntentChoices({
    super.key,
    required this.chosen,
    required this.onChosen,
  });
  final String? chosen;
  final ValueChanged<String> onChosen;

  static const reasons = [
    'Message someone',
    'Look something up',
    'Relax or fun',
    'Just checking',
  ];

  @override
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < reasons.length; i++)
          Enter(
            delayMs: 60 * i,
            rise: 12,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _Pop(
                trigger: chosen == reasons[i],
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    key: Key('reason_${reasons[i]}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      backgroundColor: chosen == reasons[i]
                          ? lighten(scope.palette.accent, 0.5)
                          : const Color(0x1FFFFFFF),
                      foregroundColor: chosen == reasons[i]
                          ? scope.palette.onBack
                          : Colors.white,
                    ),
                    onPressed: () {
                      _haptic(context, soft: true);
                      onChosen(reasons[i]);
                    },
                    child: Text(reasons[i]),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Scales its child up a little and back down whenever [trigger] turns true.
class _Pop extends StatefulWidget {
  const _Pop({required this.trigger, required this.child});
  final bool trigger;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.trigger && !old.trigger) {
      if (!PauseScope.of(context).options.reduceMotion) _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => Transform.scale(
      scale: 1 + 0.04 * math.sin(math.pi * _c.value),
      child: child,
    ),
  );
}

/// Opens today, a count-up number and a row of dots. Minutes in the app only where the
/// platform can say (Android).
class TimeCheckVisual extends StatelessWidget {
  const TimeCheckVisual({
    super.key,
    required this.opens,
    required this.label,
    this.minutes,
  });
  final int opens;
  final String label;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    final reduce = scope.options.reduceMotion;
    final detail = minutes == null
        ? null
        : minutes! <= 0
        ? 'Less than a minute in the app so far'
        : minutes! < 60
        ? '$minutes min in the app so far'
        : '${minutes! ~/ 60} h ${minutes! % 60} min in the app so far';
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        height: 260,
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${(opens * v).round()}',
              key: const Key('timeCheckCount'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 72,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              opens == 1
                  ? 'time you opened $label today'
                  : 'times you opened $label today',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 16),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 18,
              width: double.infinity,
              child: CustomPaint(
                painter: DotsPainter(
                  count: opens,
                  shown: v * DotsPainter.max.toDouble() * 1.2,
                  accent: scope.palette.accent,
                ),
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 14),
              Text(
                detail,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Press and hold a ring for 3 s. Releasing early drains it again.
class HoldVisual extends StatefulWidget {
  const HoldVisual({super.key, required this.done, required this.onDone});
  final bool done;
  final VoidCallback onDone;

  @override
  State<HoldVisual> createState() => _HoldVisualState();
}

class _HoldVisualState extends State<HoldVisual> with TickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..addStatusListener(_pressStatus);
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _holding = false;

  void _pressStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && mounted) {
      _haptic(context, strong: true);
      _burst.forward(from: 0);
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _press.dispose();
    _burst.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.done) return;
    _haptic(context, soft: true);
    setState(() => _holding = true);
    _press.forward(from: _press.value);
  }

  void _stop() {
    if (widget.done) return;
    _press.stop();
    _press.animateBack(0, duration: const Duration(milliseconds: 250));
    setState(() => _holding = false);
  }

  @override
  // A raw Listener, not a GestureDetector: tap/long-press recognizers cancel the press after
  // 500 ms or a small drift, which would reset the ring mid-hold.
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    final reduce = scope.options.reduceMotion;
    return ClockBuilder(
      running: !reduce,
      builder: (context, secs) => SizedBox(
        height: 260,
        width: double.infinity,
        child: Center(
          child: Listener(
            key: const Key('holdRing'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _start(),
            onPointerUp: (_) => _stop(),
            onPointerCancel: (_) => _stop(),
            child: SizedBox(
              width: 210,
              height: 210,
              child: AnimatedBuilder(
                animation: Listenable.merge([_press, _burst]),
                builder: (context, _) => Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: HoldPainter(
                          progress: _press.value,
                          pressed: _holding,
                          time: secs,
                          doneAge: widget.done ? _burst.value * 0.9 + 0.0 : -1,
                          accent: scope.palette.accent,
                          idlePulse: !reduce,
                        ),
                      ),
                    ),
                    if (!widget.done)
                      Text(
                        _holding ? 'Keep holding' : 'Press and hold',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else
                      Semantics(
                        label: 'Done',
                        child: const SizedBox(width: 1, height: 1),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _quotes = [
  'You can do anything, but not everything.',
  'What you pay attention to grows.',
  'Almost everything will work again if you unplug it for a few minutes.',
  "Don't confuse being busy with being productive.",
  'The present moment is the only time over which we have dominion.',
  'Do less, but better.',
  'Your attention is the most valuable thing you own.',
  'Rest is not idleness.',
  'Be where your feet are.',
  'Small choices, repeated, become who you are.',
  'Is this how you want to spend the next ten minutes?',
  'Nothing here is urgent. Breathe first.',
];

class QuoteVisual extends StatefulWidget {
  const QuoteVisual({
    super.key,
    this.ownQuotes = const [],
    this.onlyOwn = false,
    this.random,
  });
  final List<String> ownQuotes;
  final bool onlyOwn;
  final math.Random? random;

  @override
  State<QuoteVisual> createState() => _QuoteVisualState();
}

class _QuoteVisualState extends State<QuoteVisual> {
  late final String _q = () {
    final own = widget.ownQuotes;
    final pool = widget.onlyOwn && own.isNotEmpty ? own : [...own, ..._quotes];
    return pool[(widget.random ?? math.Random()).nextInt(pool.length)];
  }();

  @override
  Widget build(BuildContext context) {
    final accent = PauseScope.of(context).palette.accent;
    return SizedBox(
      height: 260,
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Enter(
            child: Text(
              '“',
              style: TextStyle(
                color: _a(accent, 0.5),
                fontSize: 80,
                height: 0.8,
                fontFamily: 'serif',
              ),
            ),
          ),
          Enter(
            delayMs: 120,
            child: Text(
              '“$_q”',
              key: const Key('quoteText'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontStyle: FontStyle.italic,
                fontFamily: 'serif',
                height: 1.25,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            tween: Tween(
              begin: PauseScope.of(context).options.reduceMotion ? 1 : 0,
              end: 1,
            ),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Container(
              width: 56 * v,
              height: 3,
              decoration: BoxDecoration(
                color: _a(accent, 0.8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AlternativeVisual extends StatelessWidget {
  const AlternativeVisual({super.key, required this.label, required this.text});
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final accent = PauseScope.of(context).palette.accent;
    return SizedBox(
      height: 260,
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Enter(
            child: Text(
              'Before you open $label:',
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 17),
            ),
          ),
          const SizedBox(height: 14),
          Enter(
            delayMs: 150,
            child: Text(
              text.isEmpty
                  ? 'Stretch, drink some water, or message someone you care about.'
                  : text,
              key: const Key('alternativeText'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Enter(
            delayMs: 300,
            child: Container(
              width: 56,
              height: 3,
              decoration: BoxDecoration(
                color: _a(accent, 0.8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tiny sum with four answers. Wrong answers shake and give a fresh sum; the right one unlocks.
class ChallengeVisual extends StatefulWidget {
  const ChallengeVisual({
    super.key,
    required this.solved,
    required this.onSolved,
    this.random,
  });
  final bool solved;
  final VoidCallback onSolved;

  /// Injected by tests so the sums are predictable.
  final math.Random? random;

  @override
  State<ChallengeVisual> createState() => _ChallengeVisualState();
}

class _ChallengeVisualState extends State<ChallengeVisual>
    with SingleTickerProviderStateMixin {
  late final math.Random _rnd = widget.random ?? math.Random();
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Timer? _retry;
  String _question = '';
  int _answer = 0;
  List<int> _choices = const [];
  int? _wrong;
  int? _right;

  @override
  void initState() {
    super.initState();
    _newPuzzle();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _newPuzzle() {
    final a = 6 + _rnd.nextInt(14);
    final b = 4 + _rnd.nextInt(11);
    if (_rnd.nextBool()) {
      _question = '$a + $b';
      _answer = a + b;
    } else {
      _question = '${a + b} − $b';
      _answer = a;
    }
    final options = <int>{};
    for (final d in [1, -1, 2, -2, 10, -10, 3]) {
      if (options.length == 3) break;
      final v = _answer + d;
      if (v > 0 && v != _answer) options.add(v);
    }
    _choices = [_answer, ...options]..shuffle(_rnd);
    _wrong = null;
    _right = null;
  }

  void _pick(int v) {
    if (widget.solved || _wrong != null) return;
    if (v == _answer) {
      _haptic(context, strong: true);
      setState(() => _right = v);
      widget.onSolved();
    } else {
      _haptic(context);
      setState(() => _wrong = v);
      if (!PauseScope.of(context).options.reduceMotion) _shake.forward(from: 0);
      _retry?.cancel();
      _retry = Timer(const Duration(milliseconds: 650), () {
        if (mounted && !widget.solved) setState(_newPuzzle);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = PauseScope.of(context);
    return SizedBox(
      height: 260,
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            _question,
            key: const Key('challengeQuestion'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 44,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pick the right answer',
            style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 15),
          ),
          const SizedBox(height: 16),
          for (var row = 0; row < 2; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col == 1) const SizedBox(width: 10),
                    Expanded(child: _choice(scope, _choices[row * 2 + col])),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _choice(PauseScope scope, int v) {
    final isWrong = _wrong == v;
    final isRight = widget.solved && v == (_right ?? _answer);
    final bg = isRight
        ? lighten(scope.palette.accent, 0.5)
        : isWrong
        ? const Color(0xFFE5737B)
        : const Color(0x1FFFFFFF);
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(
        offset: Offset(
          isWrong
              ? math.sin(_shake.value * 6 * math.pi) * 8 * (1 - _shake.value)
              : 0,
          0,
        ),
        child: child,
      ),
      child: Opacity(
        opacity: widget.solved && !isRight ? 0.35 : 1,
        child: SizedBox(
          height: 58,
          child: FilledButton(
            key: Key('choice_$v'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 58),
              backgroundColor: bg,
              foregroundColor: isRight ? scope.palette.onBack : Colors.white,
              textStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: () => _pick(v),
            child: Text('$v'),
          ),
        ),
      ),
    );
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Where the pale breathing shape sits for a given breath (0 = bottom, 1 = top), as a
/// fraction of the visual's height. Shared by the painter and the words drawn over it.
double blobPaleY(double breath) => _lerp(0.73, 0.27, breath);

/// Breathing as two soft rounded shapes that trade places: the pale one rises and grows on
/// the way in while the dark one sinks and shrinks; on the way out they come back.
class BlobsPainter extends CustomPainter {
  BlobsPainter({required this.breath, required this.accent});
  final double breath;
  final Color accent;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    if (w <= 0 || h <= 0) return;
    final e = breath.clamp(0.0, 1.0);
    final baseW = math.min(w * 0.76, h * 1.25);
    final paint = Paint()..style = PaintingStyle.fill;

    // Dark shape: starts on top, sinks and shrinks; thinnest while the two cross.
    final dw = baseW * _lerp(1.0, 0.78, e);
    final dh = h * _lerp(0.40, 0.30, e);
    final dy = _lerp(0.27, 0.73, e) * h;
    final dAlpha = _lerp(0.62, 0.34, e) - 0.14 * math.sin(math.pi * e);
    paint.color = _a(darken(accent, 0.45), dAlpha);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w / 2, dy), width: dw, height: dh),
        Radius.circular(dh * 0.42),
      ),
      paint,
    );

    // Pale shape: grows as it rises, with a faint halo.
    final lw = baseW * _lerp(0.82, 1.0, e);
    final lh = h * _lerp(0.40, 0.50, e);
    final ly = blobPaleY(e) * h;
    final pale = lighten(accent, 0.7);
    for (var i = 2; i >= 1; i--) {
      final g = 10.0 * i;
      paint.color = _a(pale, 0.07);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w / 2, ly),
            width: lw + 2 * g,
            height: lh + 2 * g,
          ),
          Radius.circular(lh * 0.42 + g),
        ),
        paint,
      );
    }
    paint.color = _a(pale, 0.96);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w / 2, ly), width: lw, height: lh),
        Radius.circular(lh * 0.42),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(BlobsPainter old) =>
      old.breath != breath || old.accent != accent;
}

/// The two shapes plus the guidance words riding on the pale one.
class BlobsVisual extends StatelessWidget {
  const BlobsVisual({
    super.key,
    required this.breath,
    required this.label,
    this.labelKey,
  });
  final double breath;
  final String label;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) {
    final accent = PauseScope.of(context).palette.accent;
    const height = 260.0;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BlobsPainter(breath: breath, accent: accent),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: blobPaleY(breath) * height - 14,
            height: 28,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 800),
                // The old word fades out in the first half, the new one in during the second.
                switchInCurve: const Interval(0.5, 1.0),
                switchOutCurve: const Interval(0.5, 1.0),
                child: Text(
                  label,
                  key: labelKey ?? ValueKey(label),
                  style: TextStyle(
                    color: darken(accent, 0.62),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One tappable row: a round badge (initial or emoji), a name and a small action word.
class ActionRowData {
  const ActionRowData({
    required this.badge,
    required this.title,
    required this.action,
    required this.onTap,
    this.image = '',
  });
  final String badge;

  /// Path of the person's or hobby's own picture; the [badge] shows when empty or unreadable.
  final String image;
  final String title;
  final String action;
  final VoidCallback onTap;
}

/// A short list of [ActionRowData] rows, used by the Call and Hobby styles.
class ActionRowsVisual extends StatelessWidget {
  const ActionRowsVisual({
    super.key,
    required this.rows,
    required this.emptyText,
  });
  final List<ActionRowData> rows;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final accent = PauseScope.of(context).palette.accent;
    return SizedBox(
      height: 260,
      width: double.infinity,
      child: rows.isEmpty
          ? Center(
              child: Text(
                emptyText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xBFFFFFFF), fontSize: 16),
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Enter(
                    delayMs: 60 * i,
                    rise: 10,
                    child: Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                      child: Material(
                        color: const Color(0x1AFFFFFF),
                        shape: StadiumBorder(
                          side: BorderSide(color: _a(accent, 0.35)),
                        ),
                        child: InkWell(
                          key: Key('actionRow_$i'),
                          customBorder: const StadiumBorder(),
                          onTap: () {
                            _haptic(context);
                            rows[i].onTap();
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: lighten(accent, 0.55),
                                  ),
                                  child: _badge(rows[i], accent),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    rows[i].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  rows[i].action,
                                  style: TextStyle(
                                    color: lighten(accent, 0.35),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The round badge of an action row: the row's own picture when it has one, else its text.
Widget _badge(ActionRowData r, Color accent) {
  final text = Text(
    r.badge,
    style: TextStyle(
      color: darken(accent, 0.6),
      fontSize: 18,
      fontWeight: FontWeight.w700,
    ),
  );
  if (r.image.isEmpty) return text;
  return ClipOval(
    child: Image.file(
      File(r.image),
      key: const Key('actionRowPhoto'),
      width: 40,
      height: 40,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => text,
    ),
  );
}
