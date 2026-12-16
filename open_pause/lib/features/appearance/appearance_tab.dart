import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/palette.dart';
import '../pause/pause_screen.dart';
import '../pause/pause_visuals.dart';
import '../permissions/permissions_screen.dart';
import 'photo_framing_screen.dart';

/// Theme and pause-screen customization, plus data controls.
class AppearanceTab extends StatelessWidget {
  const AppearanceTab({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cfg = controller.config;
        if (cfg == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final accent = cfg.accentColor | 0xFF000000;
        final isPreset = accentPresets.any((p) => p.$2 == accent);
        final hue = HSLColor.fromColor(Color(accent)).hue;
        final hasPhoto = cfg.backgroundImage.isNotEmpty;
        final palette = PausePalette.from(
          accent: accent,
          background: cfg.pauseBackground,
          image: cfg.backgroundImage,
          dim: cfg.imageDim,
          blur: cfg.imageBlur,
          fit: cfg.imageFit,
          zoom: cfg.imageZoom,
          panX: cfg.imageX,
          panY: cfg.imageY,
        );

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Text(
                'Appearance',
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Make Open Pause and your pause screen feel like yours.',
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              _PausePreview(
                palette: palette,
                options: PauseOptions.fromConfig(cfg),
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Theme',
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    key: const Key('themeModeControl'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: 'system',
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto),
                      ),
                      ButtonSegment(
                        value: 'light',
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: 'dark',
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {cfg.themeMode},
                    onSelectionChanged: (s) => controller.setThemeMode(s.first),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _Section(
                title: 'Accent colour',
                subtitle: 'Used across the app and on your pause screen.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final p in accentPresets)
                          _Swatch(
                            key: Key('accent_${p.$2.toRadixString(16)}'),
                            color: Color(p.$2),
                            name: p.$1,
                            selected: p.$2 == accent,
                            onTap: () => controller.setAccent(p.$2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text('Custom', style: text.labelLarge),
                        if (!isPreset) ...[
                          const SizedBox(width: 8),
                          Icon(
                            Icons.check_circle,
                            size: 16,
                            color: scheme.primary,
                          ),
                        ],
                      ],
                    ),
                    Slider(
                      key: const Key('hueSlider'),
                      value: hue.clamp(0, 359.0),
                      min: 0,
                      max: 359,
                      onChanged: (v) => controller.setAccent(
                        HSLColor.fromAHSL(1, v, 0.55, 0.5).toColor().toARGB32(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Section(
                title: 'Pause screen background',
                subtitle: 'A calm gradient, or your own photo.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      key: const Key('pauseBackgroundControl'),
                      spacing: 12,
                      runSpacing: 14,
                      children: [
                        for (final b in pauseBackgrounds)
                          _BgTile(
                            key: Key('bg_${b.$1}'),
                            label: b.$2,
                            selected: cfg.pauseBackground == b.$1,
                            preview: PausePalette.from(
                              accent: accent,
                              background: b.$1,
                            ),
                            onTap: () => controller.setPauseBackground(b.$1),
                          ),
                        _BgTile(
                          key: const Key('choosePhoto'),
                          label: 'Photo',
                          selected: cfg.pauseBackground == 'image' && hasPhoto,
                          imagePath: hasPhoto ? cfg.backgroundImage : null,
                          preview: PausePalette.mindful,
                          onTap: () =>
                              hasPhoto && cfg.pauseBackground != 'image'
                              ? controller.setPauseBackground('image')
                              : controller.choosePhoto(),
                        ),
                      ],
                    ),
                    if (hasPhoto) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton.icon(
                            key: const Key('changePhoto'),
                            onPressed: controller.choosePhoto,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('Change photo'),
                          ),
                          TextButton.icon(
                            key: const Key('removePhoto'),
                            onPressed: controller.clearBackgroundImage,
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Remove photo'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      _PhotoFrameCard(
                        controller: controller,
                        cfg: cfg,
                        accent: accent,
                      ),
                      const SizedBox(height: 4),
                      Text('Photo darkness', style: text.labelLarge),
                      Slider(
                        key: const Key('dimSlider'),
                        value: cfg.imageDim.toDouble(),
                        min: 0,
                        max: 90,
                        divisions: 18,
                        onChanged: (v) => controller.setImageDim(v.round()),
                      ),
                      SwitchListTile(
                        key: const Key('blurSwitch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Soft blur'),
                        subtitle: const Text(
                          'Makes the photo gentler behind the text.',
                        ),
                        value: cfg.imageBlur,
                        onChanged: controller.setImageBlur,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Section(
                title: 'Layout',
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        key: const Key('layoutControl'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 'card',
                            label: Text('Card'),
                            icon: Icon(Icons.crop_portrait_rounded),
                          ),
                          ButtonSegment(
                            value: 'full',
                            label: Text('Full screen'),
                            icon: Icon(Icons.fullscreen_rounded),
                          ),
                        ],
                        selected: {cfg.pauseLayout == 'full' ? 'full' : 'card'},
                        onSelectionChanged: (s) =>
                            controller.setPauseLayout(s.first),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('showStatsSwitch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text("Show today's stats"),
                      subtitle: const Text(
                        'Usage and opens, right on the pause screen.',
                      ),
                      value: cfg.showStats,
                      onChanged: controller.setShowStats,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Section(
                title: 'Motion & feel',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Breathing pace', style: text.labelLarge),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        key: const Key('breathPaceControl'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 'balanced',
                            label: Text('Balanced'),
                          ),
                          ButtonSegment(value: 'calm', label: Text('Calm')),
                          ButtonSegment(value: 'deep', label: Text('Deep')),
                        ],
                        selected: {cfg.breathPace},
                        onSelectionChanged: (s) =>
                            controller.setBreathPace(s.first),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      switch (cfg.breathPace) {
                        'calm' => '4 seconds in, 6 seconds out.',
                        'deep' => '5 seconds in, 5 seconds out.',
                        _ => '4 seconds in, 4 seconds out.',
                      },
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('hapticsSwitch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Haptics'),
                      subtitle: const Text(
                        'A soft tap as you breathe and when you finish.',
                      ),
                      value: cfg.haptics,
                      onChanged: controller.setHaptics,
                    ),
                    SwitchListTile(
                      key: const Key('reduceMotionSwitch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Reduce motion'),
                      subtitle: const Text(
                        'Calm, still visuals instead of continuous animation.',
                      ),
                      value: cfg.reduceMotion,
                      onChanged: controller.setReduceMotion,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Permissions & diagnostics'),
                  subtitle: Text(
                    controller.permissions?.requiredGranted ?? false
                        ? 'All required permissions granted'
                        : 'Some permissions are missing',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PermissionsScreen(controller: controller),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Delete history'),
                  subtitle: const Text(
                    'Removes the pause log stored on this phone.',
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                  onTap: controller.clearData,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.subtitle, required this.child});
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: text.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.color,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final Color color;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$name accent',
    selected: selected,
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? Icon(
                Icons.check,
                color: color.computeLuminance() > 0.55
                    ? Colors.black87
                    : Colors.white,
                size: 22,
              )
            : null,
      ),
    ),
  );
}

/// A small tile showing one background: a gradient, or the user's photo.
class _BgTile extends StatelessWidget {
  const _BgTile({
    super.key,
    required this.label,
    required this.selected,
    required this.preview,
    required this.onTap,
    this.imagePath,
  });
  final String label;
  final bool selected;
  final PausePalette preview;
  final VoidCallback onTap;
  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPhotoSlot = label == 'Photo';
    return Semantics(
      label: '$label background',
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 64,
              height: 84,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [preview.bgTop, preview.bg],
                ),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: imagePath != null
                  ? Image.file(
                      File(imagePath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.image_outlined,
                        color: Colors.white54,
                      ),
                    )
                  : isPhotoSlot
                  ? const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Colors.white70,
                    )
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A still picture of the real pause screen with the current colours, background and layout.
class _PausePreview extends StatelessWidget {
  const _PausePreview({required this.palette, required this.options});
  final PausePalette palette;
  final PauseOptions options;

  @override
  Widget build(BuildContext context) {
    // Motion off: the preview is a calm still frame and never keeps animating.
    final still = options.copyWith(reduceMotion: true);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Instagram',
          style: TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
        ),
        const SizedBox(height: 4),
        const Text(
          'Take a moment',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(
          height: 150,
          child: FittedBox(
            child: SizedBox(
              width: 300,
              height: 260,
              child: BreathingVisual(remaining: 5, total: 10),
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: const SizedBox(
            height: 3,
            width: double.infinity,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                child: ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _miniButton('Go back', palette.back, palette.onBack, null),
        const SizedBox(height: 8),
        _miniButton(
          'Continue in 5',
          Colors.transparent,
          Colors.white70,
          Colors.white24,
        ),
      ],
    );

    return PauseScope(
      palette: palette,
      options: still,
      child: ClipRRect(
        key: const Key('pausePreview'),
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 400,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PauseBackground(palette: palette),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: options.isCard
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: palette.card.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: content,
                          ),
                        )
                      : content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniButton(String label, Color bg, Color fg, Color? border) =>
      Container(
        height: 34,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(17),
          border: border == null ? null : Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );
}

/// The photo, shown as a small phone screen. Tap it to open the full-screen editor where you
/// pinch to zoom and drag to move the picture.
class _PhotoFrameCard extends StatelessWidget {
  const _PhotoFrameCard({
    required this.controller,
    required this.cfg,
    required this.accent,
  });
  final AppController controller;
  final PauseConfig cfg;
  final int accent;

  PhotoFraming get _framing => PhotoFraming(
    fit: cfg.imageFit,
    zoom: cfg.imageZoom,
    x: cfg.imageX,
    y: cfg.imageY,
  );

  Future<void> _open(BuildContext context) async {
    final result = await Navigator.of(context).push<PhotoFraming>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoFramingScreen(
          imagePath: cfg.backgroundImage,
          accent: accent,
          initial: _framing,
        ),
      ),
    );
    if (result != null) {
      await controller.setImageFraming(
        fit: result.fit,
        zoom: result.zoom,
        x: result.x,
        y: result.y,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final screen = MediaQuery.sizeOf(context);
    const width = 112.0;
    final height = width * screen.height / math.max(1, screen.width);
    final palette = PausePalette.from(
      accent: accent,
      background: 'image',
      image: cfg.backgroundImage,
      dim: cfg.imageDim,
      blur: false,
      fit: cfg.imageFit,
      zoom: cfg.imageZoom,
      panX: cfg.imageX,
      panY: cfg.imageY,
    );
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const Key('photoFrame'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: width,
                  height: height.clamp(120.0, 240.0),
                  child: PauseBackground(palette: palette),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Photo size', style: text.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      _framing.label,
                      key: const Key('photoFrameLabel'),
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap to open it full screen. Pinch to zoom and drag to move.',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.open_in_full_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
