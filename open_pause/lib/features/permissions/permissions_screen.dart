import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import 'permission_setup_screen.dart';

/// Explains *why* each permission is needed before sending the user to system Settings.
class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = controller.permissions;
        final a = controller.actions;
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          // iOS: Screen Time access (for the system shield) and notifications only.
          return Scaffold(
            appBar: AppBar(title: const Text('Permissions')),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Everything stays on your iPhone. Open Pause never reads what is '
                  'inside other apps.',
                ),
                const SizedBox(height: 16),
                _PermCard(
                  key: const Key('perm_usage'),
                  title: 'Screen Time access',
                  why:
                      'Lets Open Pause cover the apps you choose with a pause screen. '
                      'Only needed for the Screen Time shield, not for the Shortcuts route.',
                  granted: p?.usageAccess ?? false,
                  required: false,
                  onGrant: a.usage,
                ),
                _PermCard(
                  key: const Key('perm_notifications'),
                  title: 'Notifications',
                  why:
                      'Used for the optional "tap to start your pause" hand-off.',
                  granted: p?.notifications ?? false,
                  required: false,
                  onGrant: a.notifications,
                ),
              ],
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Permissions')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Open Pause needs these to notice when you open one of your chosen apps '
                'and to show the pause screen. Everything stays on your phone. '
                'Open Pause never reads what is inside other apps.',
              ),
              const SizedBox(height: 16),
              if (!(p?.requiredGranted ?? false))
                RestrictedHelpCard(controller: controller),
              _PermCard(
                key: const Key('perm_usage'),
                title: 'Usage access',
                why:
                    'Lets Open Pause see which app is in front, so it knows when a chosen app opens. '
                    'It does not see messages, screen contents or what you do in the app.',
                granted: p?.usageAccess ?? false,
                required: true,
                onGrant: a.usage,
              ),
              _PermCard(
                key: const Key('perm_overlay'),
                title: 'Display over other apps',
                why:
                    'Lets Open Pause show the pause screen on top of the app you opened.',
                granted: p?.overlay ?? false,
                required: true,
                onGrant: a.overlay,
              ),
              _PermCard(
                key: const Key('perm_notifications'),
                title: 'Notification (recommended)',
                why:
                    'Android shows a small ongoing notification while protection is on. '
                    'Without this permission it is hidden, but protection still works.',
                granted: p?.notifications ?? false,
                required: false,
                onGrant: a.notifications,
              ),
              _PermCard(
                key: const Key('perm_battery'),
                title: 'Unrestricted battery (recommended)',
                why:
                    'Some phones stop background apps to save battery. Allowing Open Pause '
                    'makes protection more reliable.',
                granted: p?.batteryUnrestricted ?? false,
                required: false,
                onGrant: a.battery,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PermCard extends StatelessWidget {
  const _PermCard({
    super.key,
    required this.title,
    required this.why,
    required this.granted,
    required this.required,
    required this.onGrant,
  });

  final String title;
  final String why;
  final bool granted;
  final bool required;
  final Future<void> Function() onGrant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  granted
                      ? Icons.check_circle
                      : (required
                            ? Icons.error_outline
                            : Icons.circle_outlined),
                  color: granted ? Colors.green : scheme.outline,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(why),
            if (!granted) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: onGrant,
                child: const Text('Open settings'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
