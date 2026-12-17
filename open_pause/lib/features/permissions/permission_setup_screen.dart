import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';

/// The first screen a new Android user sees. It cannot be skipped: until Usage access and
/// "Display over other apps" are on, Open Pause cannot do its job, so nothing else is shown.
/// Each permission says what it is for, what it does NOT do, and the exact taps to follow.
class PermissionSetupScreen extends StatefulWidget {
  const PermissionSetupScreen({
    super.key,
    required this.controller,
    required this.onDone,
  });
  final AppController controller;
  final VoidCallback onDone;

  @override
  State<PermissionSetupScreen> createState() => _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends State<PermissionSetupScreen> {
  /// Permissions the user has already opened Settings for. If one is still off after that, the
  /// "App was denied access" help card is highlighted, because that is nearly always the reason.
  final Set<String> _tried = {};

  Future<void> _grant(String id, Future<void> Function() open) async {
    setState(() => _tried.add(id));
    await open();
  }

  Future<void> _continue() async {
    final c = widget.controller;
    final p = c.permissions;
    if (p != null && !p.batteryUnrestricted) {
      c.batteryPrompted = true;
      await showBatteryDialog(context, c);
    }
    c.batteryPrompted = true;
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final p = c.permissions;
        final a = c.actions;
        final usage = p?.usageAccess ?? false;
        final overlay = p?.overlay ?? false;
        final ready = usage && overlay;
        final doneCount = (usage ? 1 : 0) + (overlay ? 1 : 0);
        final text = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final stuck =
            (_tried.contains('usage') && !usage) ||
            (_tried.contains('overlay') && !overlay);

        return PopScope(
          canPop: false,
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.pause_rounded,
                            color: scheme.onPrimary,
                            size: 30,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          "Let's set up Open Pause",
                          key: const Key('setup_title'),
                          style: text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Two quick permissions so Open Pause can work. '
                          'Everything stays on your phone.',
                          style: text.bodyLarge,
                        ),
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            key: const Key('setup_progress'),
                            value: doneCount / 2,
                            minHeight: 8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$doneCount of 2 required permissions allowed',
                          style: text.bodySmall,
                        ),
                        const SizedBox(height: 16),
                        _SetupCard(
                          key: const Key('setup_usage'),
                          guideKey: const Key('guide_usage'),
                          summary: 'See which app is open.',
                          number: 1,
                          title: 'Usage access',
                          badge: 'Required',
                          granted: usage,
                          purpose:
                              'Lets Open Pause know which app is in front, so it can pause the '
                              'apps you choose the moment you open them.',
                          never:
                              'It cannot read your messages, passwords or anything on the screen.',
                          steps: const [
                            'Tap "Allow" below.',
                            'Find "Open Pause" in the list and tap it.',
                            'Switch on "Permit usage access".',
                            'Press back to return here.',
                          ],
                          buttonLabel: 'Allow usage access',
                          onGrant: () => _grant('usage', a.usage),
                        ),
                        _SetupCard(
                          key: const Key('setup_overlay'),
                          guideKey: const Key('guide_overlay'),
                          summary: 'Show the pause on top of the app.',
                          number: 2,
                          title: 'Display over other apps',
                          badge: 'Required',
                          granted: overlay,
                          purpose:
                              'Lets Open Pause show the pause screen on top of the app you '
                              'just opened.',
                          never:
                              'It does not record or change anything in other apps.',
                          steps: const [
                            'Tap "Allow" below.',
                            'Find "Open Pause" in the list and tap it.',
                            'Switch on "Allow display over other apps".',
                            'Press back to return here.',
                          ],
                          buttonLabel: 'Allow display over other apps',
                          onGrant: () => _grant('overlay', a.overlay),
                        ),
                        RestrictedHelpCard(
                          controller: c,
                          highlight: stuck,
                          key: const Key('setup_restricted_help'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Strongly recommended',
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _SetupCard(
                          key: const Key('setup_battery'),
                          guideKey: const Key('guide_battery'),
                          summary: 'Keep Open Pause running.',
                          number: 3,
                          title: 'Unrestricted battery',
                          badge: 'Recommended',
                          granted: p?.batteryUnrestricted ?? false,
                          purpose:
                              'Stops your phone from closing Open Pause in the background. '
                              'If it is closed, no pause screen will appear.',
                          never:
                              'Open Pause is built to use very little battery.',
                          steps: const [
                            'Tap "Open battery settings" below.',
                            'Find Open Pause in the list and set it to "Unrestricted" '
                                '(on some phones: "Don\'t optimise" or "No restrictions").',
                          ],
                          buttonLabel: 'Open battery settings',
                          onGrant: () => _grant('battery', a.battery),
                        ),
                        _SetupCard(
                          key: const Key('setup_notifications'),
                          guideKey: const Key('guide_notifications'),
                          summary: 'One quiet status notification.',
                          number: 4,
                          title: 'Notifications',
                          badge: 'Optional',
                          granted: p?.notifications ?? false,
                          purpose:
                              'Android shows one quiet "Open Pause" notification while '
                              'protection is on. Protection still works if you decline.',
                          never: 'Open Pause does not send alerts or ads.',
                          steps: const ['Tap "Allow" and accept the prompt.'],
                          buttonLabel: 'Allow notifications',
                          onGrant: () =>
                              _grant('notifications', a.notifications),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('setup_continue'),
                            onPressed: ready ? _continue : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                ready
                                    ? 'Continue'
                                    : 'Allow the 2 required permissions to continue',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({
    super.key,
    required this.guideKey,
    required this.number,
    required this.title,
    required this.badge,
    required this.granted,
    required this.summary,
    required this.purpose,
    required this.never,
    required this.steps,
    required this.buttonLabel,
    required this.onGrant,
  });
  final Key guideKey;
  final int number;
  final String title;
  final String badge;
  final bool granted;

  /// One short line shown on the card. The full guide lives in the popup.
  final String summary;
  final String purpose;
  final String never;
  final List<String> steps;
  final String buttonLabel;
  final Future<void> Function() onGrant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: granted
                      ? Colors.green
                      : scheme.primaryContainer,
                  child: granted
                      ? const Icon(Icons.check, size: 18, color: Colors.white)
                      : Text(
                          '$number',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  granted ? 'Allowed' : badge,
                  style: text.labelMedium?.copyWith(
                    color: granted ? Colors.green : scheme.outline,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              summary,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (!granted) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: onGrant,
                      child: Text(buttonLabel),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    key: guideKey,
                    tooltip: 'How to allow it',
                    icon: const Icon(Icons.info_outline_rounded),
                    onPressed: () => showGuidePopup(
                      context,
                      title: title,
                      purpose: purpose,
                      never: never,
                      steps: steps,
                      actionLabel: 'Open settings',
                      onAction: onGrant,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A short popup that holds the guide text: what a permission is for, what it does not do,
/// and the exact taps. Keeps the main screens to a title, a line and a button.
Future<void> showGuidePopup(
  BuildContext context, {
  required String title,
  required String purpose,
  String? never,
  required List<String> steps,
  String? intro,
  required String actionLabel,
  required Future<void> Function() onAction,
  Key? actionKey,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        key: const Key('guide_popup'),
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(purpose),
              if (never != null) ...[
                const SizedBox(height: 6),
                Text(
                  never,
                  style: text.bodySmall?.copyWith(color: scheme.outline),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                intro ?? 'How to allow it',
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}.',
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(child: Text(steps[i])),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            key: actionKey,
            onPressed: () async {
              Navigator.of(ctx).pop();
              await onAction();
            },
            child: Text(actionLabel),
          ),
        ],
      );
    },
  );
}

/// Android's "App was denied access / Restricted setting" block hits apps installed from an
/// APK file instead of the Play Store. This is a one-line tile; the steps are in a popup.
class RestrictedHelpCard extends StatelessWidget {
  const RestrictedHelpCard({
    super.key,
    required this.controller,
    this.highlight = false,
  });
  final AppController controller;
  final bool highlight;

  static const _steps = [
    'Tap "Open App info" below.',
    'Tap the ⋮ (three dots) at the top right.',
    'Tap "Allow restricted settings" and confirm with your PIN or fingerprint.',
    'Come back here and allow the permissions again.',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = highlight ? scheme.onErrorContainer : null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: highlight ? scheme.errorContainer : scheme.surfaceContainerHigh,
      child: ListTile(
        key: const Key('restricted_help_tile'),
        leading: Icon(
          Icons.help_outline_rounded,
          color: highlight ? scheme.onErrorContainer : scheme.primary,
        ),
        title: Text(
          'Switch greyed out?',
          style: TextStyle(fontWeight: FontWeight.w700, color: fg),
        ),
        subtitle: Text('Tap for the fix', style: TextStyle(color: fg)),
        trailing: Icon(Icons.chevron_right_rounded, color: fg),
        onTap: () => showGuidePopup(
          context,
          title: 'Switch greyed out, or "App was denied access"?',
          purpose:
              'Android blocks sensitive permissions for apps installed from a file '
              '(not from the Play Store). Lift the block once and both permissions '
              'will work.',
          intro: 'How to fix it',
          steps: _steps,
          actionLabel: 'Open App info',
          actionKey: const Key('open_app_info'),
          onAction: controller.actions.appInfo,
        ),
      ),
    );
  }
}

/// The battery reminder. Android and phone makers close background apps to save power; when
/// that happens Open Pause stops and no pause appears. The dialog says so plainly and pushes
/// for "Unrestricted", but "Not now" is always available.
Future<void> showBatteryDialog(BuildContext context, AppController c) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      Widget point(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2, right: 10),
              child: Icon(Icons.warning_amber_rounded, size: 18),
            ),
            Expanded(child: Text(t)),
          ],
        ),
      );
      return AlertDialog(
        key: const Key('battery_dialog'),
        title: const Text('Keep Open Pause running'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your phone is set to limit Open Pause in the background. If you do not '
                'allow unrestricted battery use:',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 12),
              point('Android can close Open Pause without warning.'),
              point('Then no pause screen appears when you open your apps.'),
              point(
                'Protection can switch itself off after a few hours or overnight.',
              ),
              point('It may not start again after you restart your phone.'),
              const SizedBox(height: 4),
              Text(
                'Open Pause is built to use very little battery.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 12),
              Text(
                'Next, find Open Pause in the list and choose "Unrestricted" '
                '(or "Don\'t optimise").',
                style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('battery_not_now'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('battery_allow'),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await c.actions.battery();
            },
            child: const Text('Open battery settings'),
          ),
        ],
      );
    },
  );
}
