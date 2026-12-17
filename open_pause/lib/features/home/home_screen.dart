import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import '../apps/apps_screen.dart';
import '../appearance/appearance_tab.dart';
import '../permissions/permission_setup_screen.dart';
import '../permissions/permissions_screen.dart';
import '../styles/style_catalog.dart';
import '../styles/styles_tab.dart';

export '../styles/style_catalog.dart' show pauseStyles;

/// The app shell: Home, Styles and Appearance tabs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  bool _prompted = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_maybePrompt);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrompt());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_maybePrompt);
    super.dispose();
  }

  /// Once per app launch, after the permissions are known: remind about unrestricted battery
  /// (if the setup screen did not just do it), then send the user to pick apps if none are chosen.
  Future<void> _maybePrompt() async {
    if (_prompted || !mounted) return;
    final c = widget.controller;
    final p = c.permissions;
    final cfg = c.config;
    if (p == null || cfg == null) return;
    final android = defaultTargetPlatform == TargetPlatform.android;
    if (android && !p.requiredGranted) return;
    _prompted = true;
    if (android && !p.batteryUnrestricted && !c.batteryPrompted) {
      c.batteryPrompted = true;
      await showBatteryDialog(context, c);
      if (!mounted) return;
    }
    final selected = cfg.monitored.length + cfg.screenTimeSelected;
    if (selected == 0 && !c.appsPrompted) {
      c.appsPrompted = true;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AppsScreen(
            controller: c,
            intro:
                'Choose the apps you want Open Pause to pause. You can change this any time.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Widget>[
      HomeTab(
        controller: widget.controller,
        onOpenStyles: () => setState(() => _tab = 1),
      ),
      StylesTab(controller: widget.controller),
      AppearanceTab(controller: widget.controller),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            key: Key('tab_home'),
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            key: Key('tab_styles'),
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'Styles',
          ),
          NavigationDestination(
            key: Key('tab_appearance'),
            icon: Icon(Icons.palette_outlined),
            selectedIcon: Icon(Icons.palette),
            label: 'Appearance',
          ),
        ],
      ),
    );
  }
}

class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.controller,
    required this.onOpenStyles,
  });
  final AppController controller;
  final VoidCallback onOpenStyles;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final perms = controller.permissions;
        final cfg = controller.config;
        final ready = perms?.requiredGranted ?? false;
        final selected =
            (cfg?.monitored.length ?? 0) + (cfg?.screenTimeSelected ?? 0);
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;

        return SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.pause_rounded, color: scheme.onPrimary),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Open Pause',
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (controller.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: scheme.errorContainer,
                      child: ListTile(
                        leading: Icon(
                          Icons.info_outline,
                          color: scheme.onErrorContainer,
                        ),
                        title: Text(
                          controller.error!,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ),
                  ),
                _Hero(
                  controller: controller,
                  ready: ready,
                  selected: selected,
                  onToggle: (v) => _toggle(context, v, ready, selected),
                ),
                const SizedBox(height: 16),
                _StatsRow(controller: controller),
                const SizedBox(height: 16),
                if (!ready)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _NavCard(
                      icon: Icons.shield_outlined,
                      title: 'Allow permissions',
                      subtitle:
                          'Two permissions are needed before protection can start.',
                      highlight: true,
                      onTap: () => _open(
                        context,
                        PermissionsScreen(controller: controller),
                      ),
                    ),
                  ),
                _NavCard(
                  icon: Icons.apps_rounded,
                  title: 'Apps to pause',
                  subtitle: selected == 0
                      ? 'None chosen yet'
                      : '$selected selected',
                  onTap: () =>
                      _open(context, AppsScreen(controller: controller)),
                ),
                const SizedBox(height: 12),
                _NavCard(
                  icon: (cfg?.pauseStyles.length ?? 1) > 1
                      ? Icons.shuffle_rounded
                      : styleById(cfg?.pauseStyle ?? 'breathing').icon,
                  title: (cfg?.pauseStyles.length ?? 1) > 1
                      ? 'Random mix'
                      : 'Pause style',
                  subtitle: _styleSummary(
                    cfg?.pauseStyles ?? const ['breathing'],
                  ),
                  onTap: onOpenStyles,
                ),
                if (ready) ...[
                  const SizedBox(height: 12),
                  _NavCard(
                    icon: Icons.verified_user_outlined,
                    title: 'Permissions & diagnostics',
                    subtitle: perms!.batteryUnrestricted
                        ? 'All good'
                        : 'Tip: allow unrestricted battery use for reliability',
                    onTap: () => _open(
                      context,
                      PermissionsScreen(controller: controller),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static String _styleSummary(List<String> ids) {
    if (ids.length == 1) return styleById(ids.first).label;
    final names = [for (final i in ids.take(3)) styleById(i).label];
    final more = ids.length > 3 ? ' +${ids.length - 3}' : '';
    return '${names.join(', ')}$more';
  }

  /// Switching on needs permissions and at least one chosen app. If something is missing, take the
  /// user straight to it, and start protection when they come back with apps chosen.
  Future<void> _toggle(
    BuildContext context,
    bool on,
    bool ready,
    int selected,
  ) async {
    if (!on) {
      await controller.setProtection(false);
      return;
    }
    if (!ready) {
      _open(context, PermissionsScreen(controller: controller));
      return;
    }
    if (selected == 0) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Choose at least one app to pause first.'),
        ),
      );
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AppsScreen(
            controller: controller,
            intro:
                'Pick the apps to pause. Protection starts when you go back.',
          ),
        ),
      );
      final cfg = controller.config;
      if (((cfg?.monitored.length ?? 0) + (cfg?.screenTimeSelected ?? 0)) > 0) {
        await controller.setProtection(true);
      }
      return;
    }
    await controller.setProtection(true);
  }

  void _open(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.controller,
    required this.ready,
    required this.selected,
    required this.onToggle,
  });
  final AppController controller;
  final bool ready;
  final int selected;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = controller.protectionRunning;
    final subtitle = on
        ? 'Pausing $selected app(s) when you open them'
        : !ready
        ? 'Permissions needed'
        : selected == 0
        ? 'Tap to choose the apps to pause'
        : 'Switch on to start';
    final fg = scheme.onSurface;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: on
              ? scheme.primary.withValues(alpha: 0.35)
              : scheme.outlineVariant.withValues(alpha: 0.7),
        ),
        gradient: on
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.tertiaryContainer, scheme.surfaceContainer],
              )
            : null,
        color: on ? null : scheme.surfaceContainer,
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fg.withValues(alpha: 0.15),
            ),
            child: Icon(
              on
                  ? Icons.self_improvement_rounded
                  : Icons.pause_circle_outline_rounded,
              color: fg,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  on ? 'Protection is on' : 'Protection is off',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: fg,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: fg.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('protectionSwitch'),
            value: on,
            onChanged: onToggle,
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.stats;
    Widget tile(String label, int v, IconData icon) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 6),
              Text(
                '$v',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Today',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            tile('pauses', s.shown, Icons.pause_rounded),
            const SizedBox(width: 10),
            tile('went back', s.wentBack, Icons.undo_rounded),
            const SizedBox(width: 10),
            tile('continued', s.continued, Icons.arrow_forward_rounded),
          ],
        ),
      ],
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: highlight ? scheme.tertiaryContainer : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: highlight
                ? scheme.onTertiaryContainer.withValues(alpha: 0.12)
                : scheme.primaryContainer,
          ),
          child: Icon(
            icon,
            color: highlight
                ? scheme.onTertiaryContainer
                : scheme.onPrimaryContainer,
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
