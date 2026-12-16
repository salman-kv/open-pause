import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/theme/palette.dart';

/// The pause screen for iOS (Android draws the same screens natively, see PauseModules.kt).
///
/// On iOS our own app is in the foreground when this is shown (opened by the Shortcuts App Intent),
/// so plain Flutter widgets are fine here. Behaviour matches Android:
///  - Continue unlocks after the countdown, except "hold" (no wait) and
///  - "intent" needs a choice, "hold" needs a completed 3 s press.
class PauseScreen extends StatefulWidget {
  const PauseScreen({
    super.key,
    required this.request,
    required this.onGoBack,
    required this.onContinue,
    this.palette = PausePalette.navy,
  });

  final PauseRequest request;

  /// Colours from the user's Appearance settings.
  final PausePalette palette;
  final VoidCallback onGoBack;

  /// [reason] is the chosen intent, when the style asks for one.
  final void Function(String? reason) onContinue;

  @override
  State<PauseScreen> createState() => _PauseScreenState();
}

/// Hands the palette down to the style widgets.
class _PauseTheme extends InheritedWidget {
  const _PauseTheme({required this.palette, required super.child});
  final PausePalette palette;
  static PausePalette of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_PauseTheme>()?.palette ??
      PausePalette.navy;
  @override
  bool updateShouldNotify(_PauseTheme old) => old.palette != palette;
}

Color _accent(BuildContext c) => _PauseTheme.of(c).accent;

class _PauseScreenState extends State<PauseScreen> {
  late int _remaining;
  Timer? _timer;
  String? _reason;
  bool _holdDone = false;

  String get _style => widget.request.style;

  @override
  void initState() {
    super.initState();
    _remaining = _style == 'hold' ? 0 : widget.request.seconds;
    if (_remaining > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _remaining--);
        if (_remaining <= 0) _timer?.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _canContinue =>
      _remaining <= 0 &&
      (_style != 'intent' || _reason != null) &&
      (_style != 'hold' || _holdDone);

  String get _continueText {
    if (_remaining > 0) return 'Continue in $_remaining';
    if (_style == 'intent' && _reason == null) return 'Choose one to continue';
    if (_style == 'hold' && !_holdDone) return 'Hold the circle to continue';
    return 'Continue to ${widget.request.label}';
  }

  String get _title => switch (_style) {
    'intent' => 'What did you come here to do?',
    'box' => 'Box breathing',
    'quiet' => 'Pause',
    'timecheck' => 'Time check',
    'hold' => 'Hold to continue',
    'quote' => 'A thought',
    'alternative' => 'Maybe instead',
    _ => 'Take a moment',
  };

  Widget _middle() => switch (_style) {
    'box' => const _BoxBreathing(),
    'quiet' => _BigNumber(_remaining),
    'intent' => _IntentChoices(
      chosen: _reason,
      onChosen: (r) => setState(() => _reason = r),
    ),
    'timecheck' => _TimeCheck(
      opens: widget.request.opensToday,
      label: widget.request.label,
    ),
    'hold' => _HoldRing(
      done: _holdDone,
      onDone: () => setState(() => _holdDone = true),
    ),
    'quote' => const _Quote(),
    'alternative' => _Alternative(
      label: widget.request.label,
      text: widget.request.alternative,
    ),
    _ => _Breathing(remaining: _remaining),
  };

  @override
  Widget build(BuildContext context) {
    final pal = widget.palette;
    return _PauseTheme(
      palette: pal,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) widget.onGoBack();
        },
        child: Scaffold(
          backgroundColor: pal.bg,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
              child: Column(
                children: [
                  Text(
                    widget.request.label,
                    style: const TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _title,
                    key: const Key('pauseTitle'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(child: Center(child: _middle())),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      key: const Key('pauseGoBack'),
                      style: FilledButton.styleFrom(
                        backgroundColor: pal.back,
                        foregroundColor: pal.bg,
                      ),
                      onPressed: widget.onGoBack,
                      child: const Text(
                        'Go back',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      key: const Key('pauseContinue'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white24,
                        disabledBackgroundColor: Colors.white12,
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white38,
                      ),
                      onPressed: _canContinue
                          ? () => widget.onContinue(_reason)
                          : null,
                      child: Text(
                        _continueText,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------

class _BigNumber extends StatelessWidget {
  const _BigNumber(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Text(
    n > 0 ? '$n' : '',
    key: const Key('pauseNumber'),
    style: const TextStyle(
      color: Colors.white,
      fontSize: 54,
      fontWeight: FontWeight.bold,
    ),
  );
}

/// Circle that grows and shrinks every 4 s with a "Breathe in / out" hint.
class _Breathing extends StatefulWidget {
  const _Breathing({required this.remaining});
  final int remaining;
  @override
  State<_Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<_Breathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
    lowerBound: 0.62,
  )..repeat(reverse: true);
  bool _in = true;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed || s == AnimationStatus.dismissed) {
        if (mounted) setState(() => _in = s == AnimationStatus.dismissed);
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 150,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _c,
                builder: (_, _) => Transform.scale(
                  scale: _c.value,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _accent(context).withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ),
              _BigNumber(widget.remaining),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          _in ? 'Breathe in' : 'Breathe out',
          style: const TextStyle(color: Colors.white70, fontSize: 15),
        ),
      ],
    );
  }
}

/// In 4 s, hold 4 s, out 4 s, hold 4 s.
class _BoxBreathing extends StatefulWidget {
  const _BoxBreathing();
  @override
  State<_BoxBreathing> createState() => _BoxBreathingState();
}

class _BoxBreathingState extends State<_BoxBreathing>
    with SingleTickerProviderStateMixin {
  static const _names = ['Breathe in', 'Hold', 'Breathe out', 'Hold'];
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) {
      final t = _c.value * 16;
      final p = math.min(3, t ~/ 4);
      final into = t - p * 4;
      final scale = switch (p) {
        0 => 0.6 + 0.4 * (into / 4),
        1 => 1.0,
        2 => 1.0 - 0.4 * (into / 4),
        _ => 0.6,
      };
      final secs = (4 - into.floor()).clamp(1, 4);
      return SizedBox(
        width: 170,
        height: 170,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.scale(
              scale: scale,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  color: _accent(context).withValues(alpha: 0.78),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$secs',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _names[p],
                  key: const Key('boxPhase'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _IntentChoices extends StatelessWidget {
  const _IntentChoices({required this.chosen, required this.onChosen});
  final String? chosen;
  final ValueChanged<String> onChosen;

  static const reasons = [
    'Message someone',
    'Look something up',
    'Relax or fun',
    'Just checking',
  ];

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final r in reasons)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              key: Key('reason_$r'),
              style: FilledButton.styleFrom(
                backgroundColor: chosen == r
                    ? _accent(context)
                    : Colors.white12,
                foregroundColor: Colors.white,
              ),
              onPressed: () => onChosen(r),
              child: Text(
                r,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Opens today. Minutes in the app are not available on iOS (Apple keeps that data sandboxed).
class _TimeCheck extends StatelessWidget {
  const _TimeCheck({required this.opens, required this.label});
  final int opens;
  final String label;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$opens',
        key: const Key('timeCheckCount'),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 72,
          fontWeight: FontWeight.bold,
        ),
      ),
      Text(
        opens == 1
            ? 'time you opened $label today'
            : 'times you opened $label today',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white70, fontSize: 18),
      ),
    ],
  );
}

/// Press and hold a ring for 3 s. Releasing early resets it.
class _HoldRing extends StatefulWidget {
  const _HoldRing({required this.done, required this.onDone});
  final bool done;
  final VoidCallback onDone;
  @override
  State<_HoldRing> createState() => _HoldRingState();
}

class _HoldRingState extends State<_HoldRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onDone();
        });
  bool _holding = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.done) return;
    setState(() => _holding = true);
    _c.forward(from: 0);
  }

  void _stop() {
    if (widget.done) return;
    _c.stop();
    _c.value = 0;
    setState(() => _holding = false);
  }

  @override
  // A raw Listener, not a GestureDetector: tap/long-press recognizers cancel the press after
  // 500 ms or a small drift, which would reset the ring mid-hold.
  Widget build(BuildContext context) => Listener(
    key: const Key('holdRing'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => _start(),
    onPointerUp: (_) => _stop(),
    onPointerCancel: (_) => _stop(),
    child: SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              size: const Size(190, 190),
              painter: _RingPainter(
                widget.done ? 1 : _c.value,
                _accent(context),
              ),
            ),
          ),
          Text(
            widget.done
                ? 'Done'
                : (_holding ? 'Keep holding' : 'Press and hold'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(5, 5, size.width - 10, size.height - 10);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = Colors.white24;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawOval(rect, track);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class _Quote extends StatefulWidget {
  const _Quote();
  @override
  State<_Quote> createState() => _QuoteState();
}

class _QuoteState extends State<_Quote> {
  static const quotes = [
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
  late final String _q = quotes[math.Random().nextInt(quotes.length)];

  @override
  Widget build(BuildContext context) => Text(
    'â€œ$_qâ€',
    key: const Key('quoteText'),
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 26,
      fontStyle: FontStyle.italic,
      height: 1.25,
    ),
  );
}

class _Alternative extends StatelessWidget {
  const _Alternative({required this.label, required this.text});
  final String label;
  final String text;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'Before you open $label:',
        style: const TextStyle(color: Colors.white70, fontSize: 18),
      ),
      const SizedBox(height: 16),
      Text(
        text.isEmpty
            ? 'Stretch, drink some water, or message someone you care about.'
            : text,
        key: const Key('alternativeText'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 26,
          fontWeight: FontWeight.bold,
          height: 1.1,
        ),
      ),
    ],
  );
}
