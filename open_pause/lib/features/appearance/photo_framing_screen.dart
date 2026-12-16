import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/palette.dart';
import '../pause/pause_screen.dart';

/// How the photo sits on the pause screen: the mode, the zoom (100-300 %) and the pan
/// (-100..100, -100 = left / top edge, 100 = right / bottom edge).
class PhotoFraming {
  const PhotoFraming({
    this.fit = 'fill',
    this.zoom = 100,
    this.x = 0,
    this.y = 0,
  });
  final String fit;
  final int zoom;
  final int x;
  final int y;

  bool get isDefault => fit == 'fill' && zoom == 100 && x == 0 && y == 0;

  /// Short name for the settings screen.
  String get label => switch (fit) {
    'fit' => 'Fit',
    'stretch' => 'Stretch',
    'custom' =>
      zoom == 100 && x == 0 && y == 0
          ? 'Fill'
          : 'Custom, ${(zoom / 100).toStringAsFixed(1)}x',
    _ => 'Fill',
  };
}

/// Full-screen editor for the pause-screen photo. Pinch with two fingers to zoom, drag to move.
/// Fill, Fit and Stretch are one tap away. Pops with the new [PhotoFraming], or null on cancel.
class PhotoFramingScreen extends StatefulWidget {
  const PhotoFramingScreen({
    super.key,
    required this.imagePath,
    required this.accent,
    required this.initial,
  });

  final String imagePath;
  final int accent;
  final PhotoFraming initial;

  @override
  State<PhotoFramingScreen> createState() => _PhotoFramingScreenState();
}

class _PhotoFramingScreenState extends State<PhotoFramingScreen> {
  late String _fit = widget.initial.fit;
  late double _zoom = widget.initial.zoom / 100;
  late double _x = widget.initial.x / 100;
  late double _y = widget.initial.y / 100;

  Size _view = Size.zero;
  Size? _image; // the picture's own size, once it has loaded

  ImageStream? _stream;
  late final ImageStreamListener _listener;

  // The state when the current gesture began.
  double _z0 = 1;
  double _x0 = 0;
  double _y0 = 0;
  Offset _focal0 = Offset.zero;

  @override
  void initState() {
    super.initState();
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(
        () => _image = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        ),
      );
    }, onError: (_, _) {});
    _stream = FileImage(
      File(widget.imagePath),
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _start(ScaleStartDetails d) {
    // Touching the picture means "I want to place it myself": start from the plain fill.
    if (_fit != 'custom') {
      setState(() {
        _fit = 'custom';
        _zoom = 1;
        _x = 0;
        _y = 0;
      });
    }
    _z0 = _zoom;
    _x0 = _x;
    _y0 = _y;
    _focal0 = d.localFocalPoint;
  }

  /// The new pan on one axis so the point of the picture that was under the fingers when the
  /// gesture began stays under the fingers now.
  double _pan(
    double pan0,
    double zoom0,
    double zoom1,
    double focal0,
    double focal1,
    double view,
    double picture,
  ) {
    final size0 = picture * zoom0;
    final size1 = picture * zoom1;
    final left0 = -(size0 - view) * (pan0 + 1) / 2;
    final u = size0 > 0 ? (focal0 - left0) / size0 : 0.5;
    final left1 = focal1 - u * size1;
    final overflow = size1 - view;
    if (overflow <= 0.5) return 0;
    return (-2 * left1 / overflow - 1).clamp(-1.0, 1.0);
  }

  void _update(ScaleUpdateDetails d) {
    if (_view.isEmpty) return;
    final w = _view.width;
    final h = _view.height;
    // The picture as the screen first shows it (covering the screen) is the 1x size.
    final base = _image ?? _view;
    final s0 = math.max(w / base.width, h / base.height);
    final z1 = (_z0 * d.scale).clamp(1.0, 3.0);
    setState(() {
      _zoom = z1;
      _x = _pan(
        _x0,
        _z0,
        z1,
        _focal0.dx,
        d.localFocalPoint.dx,
        w,
        base.width * s0,
      );
      _y = _pan(
        _y0,
        _z0,
        z1,
        _focal0.dy,
        d.localFocalPoint.dy,
        h,
        base.height * s0,
      );
    });
  }

  void _choose(String fit) => setState(() {
    _fit = fit;
    _zoom = 1;
    _x = 0;
    _y = 0;
  });

  PhotoFraming get _result {
    final plain =
        _fit == 'custom' &&
        _zoom <= 1.001 &&
        _x.abs() < 0.005 &&
        _y.abs() < 0.005;
    if (plain) return const PhotoFraming();
    return PhotoFraming(
      fit: _fit,
      zoom: (_zoom * 100).round().clamp(100, 300),
      x: (_x * 100).round().clamp(-100, 100),
      y: (_y * 100).round().clamp(-100, 100),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final r = _result;
    // Shown a little darker than the picture is, but not blurred: easy to place.
    final palette = PausePalette.from(
      accent: widget.accent,
      background: 'image',
      image: widget.imagePath,
      dim: 18,
      blur: false,
      fit: _fit,
      zoom: (_zoom * 100).round(),
      panX: (_x * 100).round(),
      panY: (_y * 100).round(),
    );
    return Scaffold(
      key: const Key('photoFramingScreen'),
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              _view = Size(box.maxWidth, box.maxHeight);
              return GestureDetector(
                key: const Key('photoCanvas'),
                behavior: HitTestBehavior.opaque,
                onScaleStart: _start,
                onScaleUpdate: _update,
                child: PauseBackground(palette: palette),
              );
            },
          ),
          // A faint outline of where the pause card sits, to help you place the picture.
          IgnorePointer(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.88,
                heightFactor: 0.62,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white24, width: 1.2),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        key: const Key('photoFramingCancel'),
                        tooltip: 'Cancel',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                      const Spacer(),
                      FilledButton(
                        key: const Key('photoFramingDone'),
                        onPressed: () => Navigator.of(context).pop(_result),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Pinch to zoom, drag to move',
                          key: const Key('photoFramingHint'),
                          style: text.titleSmall?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.label,
                          key: const Key('photoFramingState'),
                          style: text.bodySmall?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final f in _modes)
                              ChoiceChip(
                                key: Key('fit_${f.$1}'),
                                avatar: Icon(
                                  f.$3,
                                  size: 18,
                                  color: _selected(f.$1)
                                      ? scheme.onPrimary
                                      : null,
                                ),
                                label: Text(f.$2),
                                showCheckmark: false,
                                selectedColor: scheme.primary,
                                labelStyle: _selected(f.$1)
                                    ? TextStyle(
                                        color: scheme.onPrimary,
                                        fontWeight: FontWeight.w600,
                                      )
                                    : null,
                                selected: _selected(f.$1),
                                onSelected: (_) => _choose(f.$1),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Fill" is selected until you start moving the picture; then none of the three is.
  bool _selected(String id) =>
      id == 'fill' ? (_fit == 'fill' || _result.isDefault) : _fit == id;

  static const _modes = <(String, String, IconData)>[
    ('fill', 'Fill', Icons.crop_free_rounded),
    ('fit', 'Fit', Icons.fit_screen_rounded),
    ('stretch', 'Stretch', Icons.open_in_full_rounded),
  ];
}
