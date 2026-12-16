import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import '../../core/theme/palette.dart';
import '../permissions/permissions_screen.dart';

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
                palette: PausePalette.from(
                  accent: accent,
                  background: cfg.pauseBackground,
                ),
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
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(trackHeight: 14),
                      child: Slider(
                        key: const Key('hueSlider'),
                        value: hue.clamp(0, 359.0),
                        min: 0,
                        max: 359,
                        onChanged: (v) => controller.setAccent(
                          HSLColor.fromAHSL(
                            1,
                            v,
                            0.55,
                            0.5,
                          ).toColor().toARGB32(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Section(
                title: 'Pause screen background',
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    key: const Key('pauseBackgroundControl'),
                    showSelectedIcon: false,
                    segments: [
                      for (final b in pauseBackgrounds)
                        ButtonSegment(value: b.$1, label: Text(b.$2)),
                    ],
                    selected: {cfg.pauseBackground},
                    onSelectionChanged: (s) =>
                        controller.setPauseBackground(s.first),
                  ),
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
                    borderRadius: BorderRadius.circular(24),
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
                    borderRadius: BorderRadius.circular(24),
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
            ? const Icon(Icons.check, color: Colors.white, size: 22)
            : null,
      ),
    ),
  );
}

/// A small live picture of the pause screen with the current colours.
class _PausePreview extends StatelessWidget {
  const _PausePreview({required this.palette});
  final PausePalette palette;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      key: const Key('pausePreview'),
      duration: const Duration(milliseconds: 200),
      height: 190,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Instagram',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Take a moment',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                _fakeButton('Go back', palette.back, palette.bg),
                const SizedBox(height: 8),
                _fakeButton('Continue in 5', Colors.white24, Colors.white70),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.accent.withValues(alpha: 0.8),
            ),
            alignment: Alignment.center,
            child: const Text(
              '5',
              style: TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fakeButton(String label, Color bg, Color fg) => Container(
    height: 30,
    width: 150,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Text(
      label,
      style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}
