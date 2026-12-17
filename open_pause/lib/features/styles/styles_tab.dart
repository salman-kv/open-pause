import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/palette.dart';
import '../pause/pause_screen.dart';
import 'setup_screens.dart';
import 'style_catalog.dart';

/// Choose one or more pause styles. With several selected, one is picked at random each time.
class StylesTab extends StatelessWidget {
  const StylesTab({super.key, required this.controller});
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
        final selected = cfg.pauseStyles.toSet();
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final mixed = selected.length > 1;

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Text(
                'Pause styles',
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap to choose. Pick several and Open Pause shows a different one each time.',
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              _ModeBanner(
                key: const Key('styleModeBanner'),
                mixed: mixed,
                count: selected.length,
                onAll: () => controller.setPauseStyles([
                  for (final s in styleCatalog) s.id,
                ]),
                onOne: () => controller.setPauseStyles([cfg.pauseStyles.first]),
                allSelected: selected.length == styleCatalog.length,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth > 560 ? 3 : 2;
                  const gap = 12.0;
                  final w = (c.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final s in styleCatalog)
                        SizedBox(
                          width: w,
                          child: _StyleCard(
                            info: s,
                            selected: selected.contains(s.id),
                            onTap: () => controller.toggleStyle(s.id),
                            onPreview: () => _preview(context, cfg, s.id),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (selected.contains('quote')) ...[
                const SizedBox(height: 16),
                _SetupCard(
                  key: const Key('setupQuotes'),
                  icon: Icons.format_quote_rounded,
                  title: 'My quotes',
                  summary: cfg.customQuotes.isEmpty
                      ? 'Add your own or generate some'
                      : '${cfg.customQuotes.length} of your own'
                            '${cfg.quoteMode == 'mine' ? ', only yours shown' : ', mixed with built-in'}',
                  onTap: () =>
                      _open(context, QuotesScreen(controller: controller)),
                ),
              ],
              if (selected.contains('call')) ...[
                const SizedBox(height: 16),
                _SetupCard(
                  key: const Key('setupContacts'),
                  icon: Icons.call_rounded,
                  title: 'People to call',
                  summary: cfg.favContacts.isEmpty
                      ? 'Add someone first, or this style is skipped'
                      : cfg.favContacts.map((c) => c.name).take(3).join(', ') +
                            (cfg.favContacts.length > 3
                                ? ' +${cfg.favContacts.length - 3}'
                                : ''),
                  onTap: () =>
                      _open(context, ContactsScreen(controller: controller)),
                ),
              ],
              if (selected.contains('hobby')) ...[
                const SizedBox(height: 16),
                _SetupCard(
                  key: const Key('setupHobbies'),
                  icon: Icons.interests_rounded,
                  title: 'Things I love doing',
                  summary: cfg.hobbies.isEmpty
                      ? 'Pick some, or this style is skipped'
                      : cfg.hobbies.take(4).map((h) => h.name).join(', ') +
                            (cfg.hobbies.length > 4
                                ? ' +${cfg.hobbies.length - 4}'
                                : ''),
                  onTap: () =>
                      _open(context, HobbiesScreen(controller: controller)),
                ),
              ],
              if (selected.contains('alternative')) ...[
                const SizedBox(height: 16),
                _SectionCard(
                  title: 'My alternative',
                  child: _AlternativeField(
                    initial: cfg.alternativeText,
                    onChanged: controller.setAlternativeText,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _DurationCard(
                seconds: cfg.pauseSeconds,
                onChanged: controller.setPauseSeconds,
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: 'After you continue',
                subtitle: 'Don\'t ask again for this long.',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in const [30, 60, 300, 900])
                      ChoiceChip(
                        key: Key('grace_$s'),
                        label: Text(s < 60 ? '${s}s' : '${s ~/ 60} min'),
                        selected: cfg.graceSeconds == s,
                        onSelected: (_) => controller.setGraceSeconds(s),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _open(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _preview(BuildContext context, PauseConfig cfg, String id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => PauseScreen(
          request: PauseRequest(
            pkg: 'preview',
            label: 'Instagram',
            style: id,
            seconds: 5,
            alternative: cfg.alternativeText,
            opensToday: 3,
            minutesToday: 18,
            contacts: cfg.favContacts,
            hobbies: cfg.hobbies,
            ownQuotes: cfg.customQuotes,
            onlyOwnQuotes: cfg.quoteMode == 'mine',
          ),
          palette: PausePalette.from(
            accent: cfg.accentColor,
            background: cfg.pauseBackground,
            image: cfg.backgroundImage,
            dim: cfg.imageDim,
            blur: cfg.imageBlur,
            fit: cfg.imageFit,
            zoom: cfg.imageZoom,
            panX: cfg.imageX,
            panY: cfg.imageY,
          ),
          options: PauseOptions.fromConfig(cfg),
          onGoBack: () => Navigator.of(ctx).pop(),
          onContinue: (_) => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }
}

class _ModeBanner extends StatelessWidget {
  const _ModeBanner({
    super.key,
    required this.mixed,
    required this.count,
    required this.onAll,
    required this.onOne,
    required this.allSelected,
  });
  final bool mixed;
  final int count;
  final bool allSelected;
  final VoidCallback onAll;
  final VoidCallback onOne;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: mixed ? scheme.primaryContainer : scheme.surfaceContainerHighest,
      ),
      child: Row(
        children: [
          Icon(
            mixed ? Icons.shuffle_rounded : Icons.push_pin_outlined,
            color: mixed ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mixed ? 'Random mix of $count styles' : 'One fixed style',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  mixed
                      ? 'A different one each pause, never the same twice in a row.'
                      : 'Choose more to shuffle.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('styleModeToggle'),
            onPressed: mixed && !allSelected ? onAll : (mixed ? onOne : onAll),
            child: Text(
              mixed ? (allSelected ? 'Just one' : 'Select all') : 'Shuffle all',
            ),
          ),
        ],
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.info,
    required this.selected,
    required this.onTap,
    required this.onPreview,
  });
  final StyleInfo info;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
        border: Border.all(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.6),
          width: selected ? 2 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('style_${info.id}'),
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                      ),
                      child: Icon(
                        info.icon,
                        size: 22,
                        color: selected
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      key: Key('preview_${info.id}'),
                      tooltip: 'Preview ${info.label}',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.play_circle_outline_rounded),
                      onPressed: onPreview,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              info.label,
                              style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle,
                              size: 18,
                              color: scheme.primary,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        info.blurb,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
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

/// "Pause duration": a slider card like the reference (5s ---- 60s).
class _DurationCard extends StatefulWidget {
  const _DurationCard({required this.seconds, required this.onChanged});
  final int seconds;
  final Future<void> Function(int) onChanged;

  @override
  State<_DurationCard> createState() => _DurationCardState();
}

class _DurationCardState extends State<_DurationCard> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final value = (_drag ?? widget.seconds.toDouble()).clamp(5.0, 60.0);
    final n = value.round();
    return _SectionCard(
      title: 'Pause duration',
      subtitle: 'How long you wait before Continue unlocks.',
      child: Column(
        children: [
          Row(
            children: [
              Text('5s', style: text.bodySmall),
              Expanded(
                child: Slider(
                  key: const Key('pauseSecondsSlider'),
                  value: value,
                  min: 5,
                  max: 60,
                  divisions: 11,
                  onChanged: (v) => setState(() => _drag = v),
                  onChangeEnd: (v) async {
                    await widget.onChanged(v.round());
                    if (mounted) setState(() => _drag = null);
                  },
                ),
              ),
              Text('60s', style: text.bodySmall),
            ],
          ),
          Text.rich(
            key: const Key('pauseSecondsCaption'),
            TextSpan(
              text: 'You have set a mindful pause of ',
              children: [
                TextSpan(
                  text: '$n seconds',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, this.subtitle, required this.child});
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
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle!,
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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

class _AlternativeField extends StatefulWidget {
  const _AlternativeField({required this.initial, required this.onChanged});
  final String initial;
  final Future<void> Function(String) onChanged;

  @override
  State<_AlternativeField> createState() => _AlternativeFieldState();
}

class _AlternativeFieldState extends State<_AlternativeField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 500),
      () => widget.onChanged(v),
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const Key('alternativeField'),
    controller: _text,
    maxLength: 140,
    maxLines: 2,
    decoration: const InputDecoration(labelText: 'What should I do instead?'),
    onChanged: _changed,
  );
}

/// A tappable card that opens the setup screen for a style (quotes, people, hobbies).
class _SetupCard extends StatelessWidget {
  const _SetupCard({
    super.key,
    required this.icon,
    required this.title,
    required this.summary,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Icon(icon),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
