import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/theme/palette.dart';
import 'pause_visuals.dart';

export 'pause_visuals.dart' show PauseOptions;

/// The pause screen for iOS and the in-app preview (Android draws the same screens natively,
/// see PauseModules.kt).
///
/// Two layouts: a centred dark card over the background ("card", like a dialog) or the whole
/// screen ("full"). Behaviour matches Android:
///  - Continue unlocks after the countdown, except "hold" and "challenge" (no wait),
///  - "intent" needs a choice, "hold" needs a completed 3 s press, "challenge" a right answer,
///  - "lookaway" always waits 20 s.
class PauseScreen extends StatefulWidget {
  const PauseScreen({
    super.key,
    required this.request,
    required this.onGoBack,
    required this.onContinue,
    this.palette = PausePalette.mindful,
    this.options = const PauseOptions(),
    this.random,
  });

  final PauseRequest request;

  /// Colours and background from the user's Appearance settings.
  final PausePalette palette;

  /// Layout, stats, breathing pace, haptics and motion settings.
  final PauseOptions options;
  final VoidCallback onGoBack;

  /// [reason] is the chosen intent, when the style asks for one.
  final void Function(String? reason) onContinue;

  /// Lets tests make the "challenge" sums predictable.
  final math.Random? random;

  @override
  State<PauseScreen> createState() => _PauseScreenState();
}

class _PauseScreenState extends State<PauseScreen> {
  late int _remaining;
  late final int _total;
  Timer? _timer;
  String? _reason;
  bool _holdDone = false;
  bool _solved = false;

  String get _style => widget.request.style;

  @override
  void initState() {
    super.initState();
    _total = switch (_style) {
      'hold' || 'challenge' => 0,
      'lookaway' => 20,
      _ => widget.request.seconds,
    };
    _remaining = _total;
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
      (_style != 'hold' || _holdDone) &&
      (_style != 'challenge' || _solved);

  String get _continueText {
    if (_remaining > 0) return 'Continue in $_remaining';
    if (_style == 'intent' && _reason == null) return 'Choose one to continue';
    if (_style == 'hold' && !_holdDone) return 'Hold the circle to continue';
    if (_style == 'challenge' && !_solved) return 'Solve it to continue';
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
    'lookaway' => 'Look away',
    'challenge' => 'Tiny challenge',
    _ => 'Take a moment',
  };

  String get _subtitle => switch (_style) {
    'intent' => 'Decide first, then continue.',
    'box' => 'Follow the light round the square.',
    'quiet' => 'Just be here for a moment.',
    'timecheck' => 'A quick look at today.',
    'hold' => 'Press and hold the ring.',
    'lookaway' => 'Rest your eyes for 20 seconds.',
    'challenge' => 'A little thinking before you scroll.',
    'quote' || 'alternative' => '',
    _ => 'Take a deep breath and relax.',
  };

  Widget _visual() => switch (_style) {
    'box' => BoxVisual(remaining: _remaining, total: _total),
    'quiet' => QuietVisual(remaining: _remaining, total: _total),
    'intent' => IntentChoices(
      chosen: _reason,
      onChosen: (r) => setState(() => _reason = r),
    ),
    'timecheck' => TimeCheckVisual(
      opens: widget.request.opensToday,
      label: widget.request.label,
      minutes: widget.request.minutesToday,
    ),
    'hold' => HoldVisual(
      done: _holdDone,
      onDone: () => setState(() => _holdDone = true),
    ),
    'quote' => const QuoteVisual(),
    'alternative' => AlternativeVisual(
      label: widget.request.label,
      text: widget.request.alternative,
    ),
    'lookaway' => LookAwayVisual(remaining: _remaining, total: _total),
    'challenge' => ChallengeVisual(
      solved: _solved,
      random: widget.random,
      onSolved: () => setState(() => _solved = true),
    ),
    _ => BreathingVisual(remaining: _remaining, total: _total),
  };

  @override
  Widget build(BuildContext context) {
    final pal = widget.palette;
    final opt = widget.options;
    return PauseScope(
      palette: pal,
      options: opt,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) widget.onGoBack();
        },
        child: Scaffold(
          backgroundColor: pal.bg,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PauseBackground(palette: pal),
              if (!pal.hasImage && !opt.reduceMotion)
                IgnorePointer(
                  child: ClockBuilder(
                    running: true,
                    builder: (_, s) => CustomPaint(
                      painter: AmbientPainter(s, pal.accent),
                      size: Size.infinite,
                    ),
                  ),
                ),
              SafeArea(
                child: opt.isCard
                    ? LayoutBuilder(
                        builder: (context, box) => Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: 440,
                              maxHeight: box.maxHeight - 24,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Enter(rise: 28, child: _card(pal)),
                            ),
                          ),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
                        child: _fullColumn(pal),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(PausePalette pal) => DecoratedBox(
    decoration: BoxDecoration(
      color: pal.card.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 40,
          offset: Offset(0, 16),
        ),
      ],
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Enter(delayMs: 60, rise: 12, child: _header()),
          const SizedBox(height: 8),
          Enter(delayMs: 120, rise: 12, child: _visual()),
          const SizedBox(height: 14),
          Enter(delayMs: 200, rise: 12, child: _footer(pal)),
        ],
      ),
    ),
  );

  Widget _fullColumn(PausePalette pal) => Column(
    children: [
      Enter(delayMs: 40, rise: 12, child: _header()),
      Expanded(
        child: Enter(delayMs: 100, rise: 12, child: Center(child: _visual())),
      ),
      Enter(delayMs: 180, rise: 12, child: _footer(pal)),
    ],
  );

  Widget _header() {
    final sub = _subtitle;
    return Column(
      children: [
        Text(
          widget.request.label,
          style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 14),
        ),
        const SizedBox(height: 6),
        Text(
          _title,
          key: const Key('pauseTitle'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 15),
          ),
        ],
      ],
    );
  }

  Widget _footer(PausePalette pal) {
    final r = widget.request;
    final showStats = widget.options.showStats;
    final minutes = r.minutesToday;
    return Column(
      children: [
        if (_total > 0) _ProgressBar(fraction: (_total - _remaining) / _total),
        if (showStats) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              if (minutes != null)
                Expanded(
                  child: _Stat(
                    key: const Key('statUsage'),
                    label: "Today's usage",
                    value: minutes <= 0
                        ? 'Under a minute'
                        : minutes < 60
                        ? '$minutes mins'
                        : '${minutes ~/ 60} h ${minutes % 60} min',
                  ),
                ),
              Expanded(
                child: _Stat(
                  key: const Key('statOpens'),
                  label: 'Opens today',
                  value: r.opensToday == 1 ? '1 time' : '${r.opensToday} times',
                  alignEnd: minutes != null,
                  center: minutes == null,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            key: const Key('pauseGoBack'),
            style: FilledButton.styleFrom(
              backgroundColor: pal.back,
              foregroundColor: pal.onBack,
            ),
            onPressed: widget.onGoBack,
            child: const Text(
              'Go back',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _continueButton(pal),
      ],
    );
  }

  /// A ghost pill that fills left to right while the countdown runs, then turns solid.
  Widget _continueButton(PausePalette pal) {
    final enabled = _canContinue;
    final frac = _total > 0
        ? ((_total - _remaining) / _total).clamp(0.0, 1.0)
        : 0.0;
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        key: const Key('pauseContinue'),
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: lighten(pal.accent, 0.55),
          foregroundColor: pal.onBack,
          disabledBackgroundColor: Colors.transparent,
          disabledForegroundColor: Colors.white.withValues(alpha: 0.78),
          side: enabled
              ? null
              : BorderSide(color: Colors.white.withValues(alpha: 0.22)),
        ),
        onPressed: enabled ? () => widget.onContinue(_reason) : null,
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                if (!enabled)
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: frac),
                      duration: const Duration(milliseconds: 900),
                      builder: (_, v, _) => Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: v,
                          heightFactor: 1,
                          child: ColoredBox(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                    ),
                  ),
                Center(
                  child: Text(
                    _continueText,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient or picture, with the scrim and optional soft blur for pictures.
class PauseBackground extends StatelessWidget {
  const PauseBackground({super.key, required this.palette});
  final PausePalette palette;

  @override
  Widget build(BuildContext context) {
    final gradient = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.bgTop, palette.bg],
        ),
      ),
    );
    if (!palette.hasImage) return gradient;
    final fit = palette.fit;
    final custom = fit == 'custom';
    final align = Alignment(
      custom ? palette.panX : 0,
      custom ? palette.panY : 0,
    );
    // fill / custom: cover the screen (custom zooms in about the pan point, so the pan value
    // slides the picture from one edge to the other); fit: the whole picture; stretch: distorts.
    Widget img = Image.file(
      File(palette.image),
      fit: switch (fit) {
        'fit' => BoxFit.contain,
        'stretch' => BoxFit.fill,
        _ => BoxFit.cover,
      },
      alignment: align,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => gradient,
    );
    if (custom && palette.zoom > 1) {
      img = Transform.scale(
        key: const Key('imageZoomed'),
        scale: palette.zoom,
        alignment: align,
        child: img,
      );
    }
    if (palette.blur) {
      img = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: fit == 'fit' ? img : Transform.scale(scale: 1.08, child: img),
      );
    }
    img = ClipRect(child: img);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: palette.bg),
        img,
        ColoredBox(
          key: const Key('imageScrim'),
          color: Colors.black.withValues(alpha: palette.dim),
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: SizedBox(
      height: 4,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: Colors.white.withValues(alpha: 0.14)),
          ),
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: fraction.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 900),
              builder: (_, v, _) => Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  key: const Key('pauseProgress'),
                  widthFactor: v,
                  heightFactor: 1,
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.label,
    required this.value,
    this.alignEnd = false,
    this.center = false,
  });
  final String label;
  final String value;
  final bool alignEnd;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final align = center
        ? CrossAxisAlignment.center
        : alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
