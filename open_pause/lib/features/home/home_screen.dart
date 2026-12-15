import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import '../apps/apps_screen.dart';
import '../permissions/permissions_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final perms = controller.permissions;
        final cfg = controller.config;
        final ready = perms?.requiredGranted ?? false;
        final selected = (cfg?.monitored.length ?? 0) + (cfg?.screenTimeSelected ?? 0);

        return Scaffold(
          appBar: AppBar(title: const Text('Open Pause')),
          body: RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (controller.error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(controller.error!),
                    ),
                  ),
                _StatusCard(controller: controller, ready: ready, selected: selected),
                const SizedBox(height: 12),
                if (!ready)
                  _NavCard(
                    icon: Icons.shield_outlined,
                    title: 'Allow permissions',
                    subtitle: 'Two permissions are needed before protection can start.',
                    onTap: () => _open(context, PermissionsScreen(controller: controller)),
                  ),
                _NavCard(
                  icon: Icons.apps,
                  title: 'Apps to pause',
                  subtitle: selected == 0 ? 'None chosen yet' : '$selected selected',
                  onTap: () => _open(context, AppsScreen(controller: controller)),
                ),
                if (ready)
                  _NavCard(
                    icon: Icons.verified_user_outlined,
                    title: 'Permissions & diagnostics',
                    subtitle: perms!.batteryUnrestricted
                        ? 'All good'
                        : 'Tip: allow unrestricted battery use for reliability',
                    onTap: () => _open(context, PermissionsScreen(controller: controller)),
                  ),
                const SizedBox(height: 8),
                _PauseSettings(controller: controller),
                const SizedBox(height: 12),
                _StatsCard(controller: controller),
              ],
            ),
          ),
        );
      },
    );
  }

  void _open(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.controller, required this.ready, required this.selected});
  final AppController controller;
  final bool ready;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final on = controller.protectionRunning;
    final canEnable = ready && selected > 0;
    final subtitle = on
        ? 'Pausing $selected app(s) when you open them'
        : !ready
            ? 'Permissions needed'
            : selected == 0
                ? 'Choose at least one app'
                : 'Tap to start';
    return Card(
      child: SwitchListTile(
        key: const Key('protectionSwitch'),
        title: Text(on ? 'Protection is on' : 'Protection is off',
            style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle),
        value: on,
        onChanged: (on || canEnable) ? controller.setProtection : null,
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
}

/// Pause style ids (must match PauseStyles in Storage.kt) and their chip labels.
const pauseStyles = <(String, String)>[
  ('breathing', 'Breathing'),
  ('box', 'Box breathing'),
  ('quiet', 'Quiet countdown'),
  ('intent', 'Ask my intent'),
  ('timecheck', 'Time check'),
  ('hold', 'Hold to continue'),
  ('quote', 'Quote'),
  ('alternative', 'My alternative'),
];

const pauseStyleHelp = <String, String>{
  'breathing': 'A slow breathing circle while the countdown runs.',
  'box': 'Breathe in, hold, out, hold: four seconds each.',
  'quiet': 'Just a number counting down.',
  'intent': 'Pick why you are opening the app before you can continue.',
  'timecheck': 'Shows how often and how long you used the app today.',
  'hold': 'Press and hold a circle for 3 seconds. No waiting.',
  'quote': 'A short thought, different each time.',
  'alternative': 'Shows your own "do this instead" line.',
};

class _AlternativeField extends StatefulWidget {
  const _AlternativeField({required this.initial, required this.onChanged});
  final String initial;
  final Future<void> Function(String) onChanged;

  @override
  State<_AlternativeField> createState() => _AlternativeFieldState();
}

class _AlternativeFieldState extends State<_AlternativeField> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () => widget.onChanged(v));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          key: const Key('alternativeField'),
          controller: _text,
          maxLength: 140,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'What should I do instead?',
            border: OutlineInputBorder(),
          ),
          onChanged: _changed,
        ),
      );
}

class _PauseSettings extends StatelessWidget {
  const _PauseSettings({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final cfg = controller.config;
    if (cfg == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pause style', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final s in pauseStyles)
                ChoiceChip(
                  key: Key('style_${s.$1}'),
                  label: Text(s.$2),
                  selected: cfg.pauseStyle == s.$1,
                  onSelected: (_) => controller.setPauseStyle(s.$1),
                ),
            ]),
            const SizedBox(height: 4),
            Text(
              pauseStyleHelp[cfg.pauseStyle] ?? '',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (cfg.pauseStyle == 'alternative')
              _AlternativeField(
                initial: cfg.alternativeText,
                onChanged: controller.setAlternativeText,
              ),
            const SizedBox(height: 16),
            Text('Pause length', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final s in const [5, 10, 15, 30])
                ChoiceChip(
                  key: Key('pause_$s'),
                  label: Text('${s}s'),
                  selected: cfg.pauseSeconds == s,
                  onSelected: (_) => controller.setPauseSeconds(s),
                ),
            ]),
            const SizedBox(height: 16),
            Text('After you continue, don\'t ask again for',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final s in const [30, 60, 300, 900])
                ChoiceChip(
                  key: Key('grace_$s'),
                  label: Text(s < 60 ? '${s}s' : '${s ~/ 60} min'),
                  selected: cfg.graceSeconds == s,
                  onSelected: (_) => controller.setGraceSeconds(s),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.stats;
    Widget cell(String label, int v) => Expanded(
          child: Column(children: [
            Text('$v', style: Theme.of(context).textTheme.headlineMedium),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Today', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(children: [
              cell('pauses', s.shown),
              cell('went back', s.wentBack),
              cell('continued', s.continued),
            ]),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: controller.clearData,
                child: const Text('Delete history'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
