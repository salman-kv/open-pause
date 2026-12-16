import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';

/// Apps that the Shortcuts route knows how to send you back to. Keys must match KnownApp in
/// ios/Runner/OpenPauseIntent.swift.
const iosKnownApps = <(String, String)>[
  ('instagram', 'Instagram'),
  ('youtube', 'YouTube'),
  ('tiktok', 'TikTok'),
  ('facebook', 'Facebook'),
  ('x', 'X (Twitter)'),
  ('snapchat', 'Snapchat'),
  ('reddit', 'Reddit'),
  ('whatsapp', 'WhatsApp'),
];

/// iOS cannot list installed apps, so apps are chosen two ways (see PLAN.md section 10):
///  1. Apple's Screen Time picker: a system shield (text only, needs Apple's approval).
///  2. Shortcuts automations: our own full pause screens (any style), set up once per app.
class IosAppsBody extends StatelessWidget {
  const IosAppsBody({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final cfg = controller.config;
    final chosen = cfg?.monitored ?? const <String>{};
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Screen Time shield', style: text.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'iOS covers the chosen apps with its own screen: a short message, then Go back '
                  'or Continue. It cannot show animations or ask questions.',
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilledButton.tonal(
                      key: const Key('pickScreenTimeApps'),
                      onPressed: controller.pickScreenTimeApps,
                      child: const Text('Choose apps'),
                    ),
                    const SizedBox(width: 12),
                    Text('${cfg?.screenTimeSelected ?? 0} selected'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Full pause screens (Shortcuts)', style: text.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'All pause styles work this way. For each app you pick, add one Shortcuts '
                  'automation once:\n'
                  '1. Shortcuts > Automation > New > App > Is Opened, choose the app.\n'
                  '2. Add the action "Pause before opening" from Open Pause and pick the same app.\n'
                  '3. Set it to Run Immediately and turn off Notify When Run.',
                ),
              ],
            ),
          ),
        ),
        for (final a in iosKnownApps)
          SwitchListTile(
            key: Key('ios_app_${a.$1}'),
            title: Text(a.$2),
            subtitle: const Text('Needs its Shortcuts automation'),
            value: chosen.contains(a.$1),
            onChanged: (v) => controller.toggleApp(a.$1, v),
          ),
      ],
    );
  }
}
