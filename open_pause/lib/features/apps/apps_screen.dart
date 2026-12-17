import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import 'ios_apps_body.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key, required this.controller, this.intro});
  final AppController controller;

  /// Shown above the list when the screen opens automatically (first run, or switching on with no apps).
  final String? intro;

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return ListenableBuilder(
        listenable: c,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('Apps to pause')),
          body: IosAppsBody(controller: c),
        ),
      );
    }
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final selected = c.config?.monitored ?? const <String>{};
        final q = _query.toLowerCase();
        final apps =
            c.apps.where((a) => a.label.toLowerCase().contains(q)).toList()
              // Selected apps first, then alphabetical (already sorted natively).
              ..sort((a, b) {
                final sa = selected.contains(a.package),
                    sb = selected.contains(b.package);
                if (sa != sb) return sa ? -1 : 1;
                return a.label.toLowerCase().compareTo(b.label.toLowerCase());
              });
        return Scaffold(
          appBar: AppBar(
            title: const Text('Apps to pause'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SearchBar(
                  hintText: 'Search apps',
                  leading: const Icon(Icons.search),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
          ),
          body: Column(
            children: [
              if (widget.intro != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Card(
                    key: const Key('apps_intro'),
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            Icons.touch_app_rounded,
                            color: Theme.of(
                              context,
                            ).colorScheme.onTertiaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(widget.intro!)),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Some apps, such as the system Settings, block pause screens on top of them, '
                  'so they are not listed.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: c.loadingApps && c.apps.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        itemCount: apps.length,
                        itemBuilder: (context, i) {
                          final app = apps[i];
                          return SwitchListTile(
                            key: Key('app_${app.package}'),
                            secondary: Image.memory(
                              app.icon,
                              width: 40,
                              height: 40,
                              gaplessPlayback: true,
                            ),
                            title: Text(app.label),
                            subtitle: Text(
                              app.package,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            value: selected.contains(app.package),
                            onChanged: (v) => c.toggleApp(app.package, v),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
