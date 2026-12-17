import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/platform/pause_platform_service.dart';
import '../../core/state/app_controller.dart';
import 'hobby_catalog.dart';
import 'quote_library.dart';

Widget _card(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget child,
}) {
  final scheme = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Add your own quotes, or generate a suggestion and keep the ones you like.
class QuotesScreen extends StatefulWidget {
  const QuotesScreen({super.key, required this.controller, this.random});
  final AppController controller;

  /// Injectable for tests.
  final math.Random? random;

  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  final _field = TextEditingController();
  late final math.Random _rng = widget.random ?? math.Random();
  String? _theme; // null = any
  String? _suggestion;
  bool _exhausted = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final q = _field.text.trim();
    if (q.isEmpty) return;
    await widget.controller.addQuote(q);
    _field.clear();
  }

  void _generate() {
    final mine = widget.controller.config?.customQuotes.toSet() ?? {};
    final s =
        generateQuote(_rng, {...mine, ?_suggestion}, theme: _theme) ??
        generateQuote(_rng, mine, theme: _theme);
    setState(() {
      _suggestion = s;
      _exhausted = s == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('My quotes')),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final cfg = widget.controller.config;
          final mine = cfg?.customQuotes ?? const <String>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              _card(
                context,
                title: 'Write your own',
                subtitle:
                    'Anything that helps you pause. Up to 200 characters.',
                child: Column(
                  children: [
                    TextField(
                      key: const Key('quoteField'),
                      controller: _field,
                      maxLength: 200,
                      maxLines: 3,
                      minLines: 1,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Your quote',
                      ),
                      onSubmitted: (_) => _add(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        key: const Key('quoteAdd'),
                        onPressed: _add,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add'),
                      ),
                    ),
                  ],
                ),
              ),
              _card(
                context,
                title: 'Generate one',
                subtitle:
                    'A fresh suggestion from the built-in library. Keep it or try another.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          key: const Key('theme_any'),
                          label: const Text('Any'),
                          selected: _theme == null,
                          onSelected: (_) => setState(() => _theme = null),
                        ),
                        for (final t in quoteThemes)
                          ChoiceChip(
                            key: Key('theme_$t'),
                            label: Text(t),
                            selected: _theme == t,
                            onSelected: (_) => setState(() => _theme = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_suggestion != null)
                      Container(
                        key: const Key('quoteSuggestion'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          '“$_suggestion”',
                          style: const TextStyle(
                            fontStyle: FontStyle.italic,
                            fontSize: 16,
                            height: 1.3,
                          ),
                        ),
                      ),
                    if (_exhausted)
                      Text(
                        'You already have every suggestion from this theme.',
                        key: const Key('quoteExhausted'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          key: const Key('quoteGenerate'),
                          onPressed: _generate,
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: Text(
                            _suggestion == null ? 'Generate' : 'Another',
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_suggestion != null)
                          FilledButton(
                            key: const Key('quoteKeep'),
                            onPressed: () async {
                              await widget.controller.addQuote(_suggestion!);
                              if (mounted) setState(() => _suggestion = null);
                            },
                            child: const Text('Keep it'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _card(
                context,
                title: 'Which quotes to show',
                child: SegmentedButton<String>(
                  key: const Key('quoteMode'),
                  segments: const [
                    ButtonSegment(value: 'mix', label: Text('Mine + built-in')),
                    ButtonSegment(value: 'mine', label: Text('Only mine')),
                  ],
                  selected: {cfg?.quoteMode ?? 'mix'},
                  onSelectionChanged: (s) =>
                      widget.controller.setQuoteMode(s.first),
                ),
              ),
              _card(
                context,
                title: 'Your quotes (${mine.length})',
                child: mine.isEmpty
                    ? Text(
                        'None yet. Built-in quotes are used until you add some.',
                        key: const Key('quotesEmpty'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < mine.length; i++)
                            ListTile(
                              key: Key('quoteRow_$i'),
                              contentPadding: EdgeInsets.zero,
                              title: Text('“${mine[i]}”'),
                              trailing: IconButton(
                                key: Key('quoteDelete_$i'),
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () =>
                                    widget.controller.removeQuote(mine[i]),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The people the "Call someone" style offers.
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key, required this.controller});
  final AppController controller;

  Future<void> _add(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await controller.addContactFromPicker();
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Nothing added. It may be cancelled, already saved, or the list is full.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('People to call')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final people = controller.config?.favContacts ?? const <FavContact>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              _card(
                context,
                title: 'Pick up to $maxFavContacts people',
                subtitle:
                    'You choose each person in your phone\'s own contact list, so Open '
                    'Pause never sees the rest of your contacts. Only the name and number you pick '
                    'are saved, on this phone. Tapping a name opens the dialer; you press call.',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const Key('contactAdd'),
                    onPressed: people.length >= maxFavContacts
                        ? null
                        : () => _add(context),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Add from contacts'),
                  ),
                ),
              ),
              _card(
                context,
                title: 'Your people (${people.length})',
                child: people.isEmpty
                    ? Text(
                        'Nobody yet. The Call style is skipped until you add someone.',
                        key: const Key('contactsEmpty'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < people.length; i++)
                            ListTile(
                              key: Key('contactRow_$i'),
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                child: Text(
                                  people[i].name.trim().isEmpty
                                      ? '?'
                                      : people[i].name.trim()[0].toUpperCase(),
                                ),
                              ),
                              title: Text(people[i].name),
                              subtitle: Text(people[i].number),
                              trailing: IconButton(
                                key: Key('contactDelete_$i'),
                                tooltip: 'Remove',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () =>
                                    controller.removeContact(people[i]),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The round picture of a hobby: its own photo when it has one, else its emoji.
class HobbyAvatar extends StatelessWidget {
  const HobbyAvatar(this.hobby, {super.key, this.size = 40});
  final Hobby hobby;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final emoji = Text(
      hobbyEmoji(hobby.name),
      style: TextStyle(fontSize: size * 0.48),
    );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primaryContainer,
      ),
      child: hobby.image.isEmpty
          ? emoji
          : ClipOval(
              child: Image.file(
                File(hobby.image),
                key: const Key('hobbyPhoto'),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => emoji,
              ),
            ),
    );
  }
}

/// The things you would rather be doing than scrolling: ready-made, suggested, or your own with
/// a name and, if you like, a picture.
class HobbiesScreen extends StatelessWidget {
  const HobbiesScreen({super.key, required this.controller});
  final AppController controller;

  String _key(String name) => name.toLowerCase().replaceAll(' ', '_');

  Future<void> _edit(BuildContext context, Hobby? existing) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showModalBottomSheet<_HobbyDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _HobbyEditor(controller: controller, existing: existing),
    );
    if (result == null) return;
    final ok = existing == null
        ? await controller.addHobby(result.name, image: result.image)
        : await controller.editHobby(
            existing,
            name: result.name,
            image: result.image,
          );
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'That name is empty, already in your list, or the list is full.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Things I love doing')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final mine = controller.config?.hobbies ?? const <Hobby>[];
          bool on(String n) =>
              mine.any((h) => h.name.toLowerCase() == n.toLowerCase());
          final full = mine.length >= maxHobbies;
          final ideas = [
            for (final e in hobbySuggestions.entries)
              if (!on(e.key)) e,
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              _card(
                context,
                title: 'Your hobbies (${mine.length}/$maxHobbies)',
                subtitle:
                    'When an app opens, the pause suggests up to three of these. '
                    'Choosing one takes you home. Tap one to rename it or give it a picture.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mine.isEmpty)
                      Text(
                        'Nothing picked yet. The Hobby style is skipped until you choose something.',
                        key: const Key('hobbiesEmpty'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    for (var i = 0; i < mine.length; i++)
                      ListTile(
                        key: Key('hobbyRow_$i'),
                        contentPadding: EdgeInsets.zero,
                        leading: HobbyAvatar(mine[i]),
                        title: Text(mine[i].name),
                        subtitle: Text(
                          mine[i].image.isEmpty
                              ? 'Tap to edit'
                              : 'Has your picture',
                        ),
                        onTap: () => _edit(context, mine[i]),
                        trailing: IconButton(
                          key: Key('hobbyDelete_$i'),
                          tooltip: 'Remove',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => controller.removeHobby(mine[i]),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('hobbyNew'),
                      onPressed: full ? null : () => _edit(context, null),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Add your own'),
                    ),
                  ],
                ),
              ),
              _card(
                context,
                title: 'Quick picks',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in hobbyPresets.entries)
                      FilterChip(
                        key: Key('hobby_${_key(e.key)}'),
                        label: Text('${e.value} ${e.key}'),
                        selected: on(e.key),
                        onSelected: (!on(e.key) && full)
                            ? null
                            : (_) => controller.toggleHobby(e.key),
                      ),
                  ],
                ),
              ),
              _card(
                context,
                title: 'Ideas for you',
                subtitle: 'Small things that fill a few minutes. Tap to add.',
                child: ideas.isEmpty
                    ? Text(
                        'You have added every idea. Nice.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final e in ideas)
                            ActionChip(
                              key: Key('idea_${_key(e.key)}'),
                              label: Text('${e.value} ${e.key}'),
                              onPressed: full
                                  ? null
                                  : () => controller.addHobby(e.key),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HobbyDraft {
  const _HobbyDraft(this.name, this.image);
  final String name;
  final String image;
}

/// Bottom sheet to name a hobby and choose, change or remove its picture.
class _HobbyEditor extends StatefulWidget {
  const _HobbyEditor({required this.controller, this.existing});
  final AppController controller;
  final Hobby? existing;

  @override
  State<_HobbyEditor> createState() => _HobbyEditorState();
}

class _HobbyEditorState extends State<_HobbyEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late String _image = widget.existing?.image ?? '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final path = await widget.controller.pickHobbyImage();
    if (path != null && mounted) setState(() => _image = path);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        4,
        24,
        24 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.existing == null ? 'Add a hobby' : 'Edit hobby',
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              HobbyAvatar(
                Hobby(_name.text.isEmpty ? '?' : _name.text, _image),
                size: 72,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('hobbyPhotoPick'),
                      onPressed: _pick,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(_image.isEmpty ? 'Choose picture' : 'Change'),
                    ),
                    if (_image.isNotEmpty)
                      TextButton(
                        key: const Key('hobbyPhotoRemove'),
                        onPressed: () => setState(() => _image = ''),
                        child: const Text('Remove'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('hobbyName'),
            controller: _name,
            maxLength: 40,
            autofocus: widget.existing == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Name, e.g. Gardening',
            ),
            onChanged: (_) => setState(() {}),
          ),
          Text(
            'Without a picture, a small emoji is used.',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('hobbySave'),
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pop(_HobbyDraft(_name.text.trim(), _image)),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
