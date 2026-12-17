import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';
import 'package:open_pause/core/theme/palette.dart';
import 'package:open_pause/features/pause/pause_screen.dart';
import 'package:open_pause/features/styles/hobby_catalog.dart';
import 'package:open_pause/features/styles/quote_library.dart';
import 'package:open_pause/features/styles/setup_screens.dart';

import 'widget_test.dart' show FakePlatform;

Future<(AppController, FakePlatform)> _controller() async {
  final fake = FakePlatform(granted: true);
  final c = AppController(
    fake,
    pollPendingPause: false,
    hobbyPhotoPicker: () async => '/tmp/picked.jpg',
  );
  await c.refresh();
  return (c, fake);
}

Future<void> _show(WidgetTester t, Widget w) async {
  t.view.physicalSize = const Size(900, 5000);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: w));
  await t.pump();
}

void main() {
  group('quotes', () {
    testWidgets('a quote you type is saved, and can be deleted', (t) async {
      final (c, fake) = await _controller();
      await _show(t, QuotesScreen(controller: c));
      expect(find.byKey(const Key('quotesEmpty')), findsOneWidget);

      await t.enterText(
        find.byKey(const Key('quoteField')),
        '  Look up from the screen.  ',
      );
      await t.tap(find.byKey(const Key('quoteAdd')));
      await t.pump();
      expect(fake.cfg.customQuotes, ['Look up from the screen.']);
      expect(find.text('“Look up from the screen.”'), findsOneWidget);

      // Blank and duplicate quotes are ignored.
      await t.enterText(find.byKey(const Key('quoteField')), '   ');
      await t.tap(find.byKey(const Key('quoteAdd')));
      await t.enterText(
        find.byKey(const Key('quoteField')),
        'Look up from the screen.',
      );
      await t.tap(find.byKey(const Key('quoteAdd')));
      await t.pump();
      expect(fake.cfg.customQuotes.length, 1);

      await t.tap(find.byKey(const Key('quoteDelete_0')));
      await t.pump();
      expect(fake.cfg.customQuotes, isEmpty);
    });

    testWidgets('Generate suggests a library quote; Keep it saves it', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, QuotesScreen(controller: c, random: math.Random(3)));
      expect(find.byKey(const Key('quoteSuggestion')), findsNothing);

      await t.tap(find.byKey(const Key('theme_Focus')));
      await t.tap(find.byKey(const Key('quoteGenerate')));
      await t.pump();
      final shown = t.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('quoteSuggestion')),
          matching: find.byType(Text),
        ),
      );
      final text = shown.data!.replaceAll('“', '').replaceAll('”', '');
      expect(quoteLibrary['Focus'], contains(text));

      await t.tap(find.byKey(const Key('quoteKeep')));
      await t.pump();
      expect(fake.cfg.customQuotes, [text]);
      expect(find.byKey(const Key('quoteSuggestion')), findsNothing);

      // Generating again never offers one you already kept.
      for (var i = 0; i < 12; i++) {
        await t.tap(find.byKey(const Key('quoteGenerate')));
        await t.pump();
        final s = t
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('quoteSuggestion')),
                matching: find.byType(Text),
              ),
            )
            .data!;
        expect(s.contains(text), isFalse);
      }
    });

    testWidgets('"Only mine" is saved', (t) async {
      final (c, fake) = await _controller();
      await _show(t, QuotesScreen(controller: c));
      await t.tap(find.text('Only mine'));
      await t.pump();
      expect(fake.cfg.quoteMode, 'mine');
    });

    test('generateQuote skips taken quotes and says when none are left', () {
      final all = {for (final l in quoteLibrary.values) ...l};
      expect(generateQuote(math.Random(1), all), isNull);
      final one = generateQuote(
        math.Random(1),
        all.difference({'Do less, but better.'}),
      );
      expect(one, 'Do less, but better.');
    });
  });

  group('people to call', () {
    testWidgets('adds the picked person, ignores duplicates, removes', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, ContactsScreen(controller: c));
      expect(find.byKey(const Key('contactsEmpty')), findsOneWidget);

      fake.nextPick = const FavContact('Mum', '+971 50 123 4567');
      await t.tap(find.byKey(const Key('contactAdd')));
      await t.pumpAndSettle();
      expect(fake.cfg.favContacts, [
        const FavContact('Mum', '+971 50 123 4567'),
      ]);
      expect(find.text('Mum'), findsOneWidget);

      // The same number written differently is the same person.
      fake.nextPick = const FavContact('Mother', '0971501234567');
      await t.tap(find.byKey(const Key('contactAdd')));
      await t.pumpAndSettle();
      expect(fake.cfg.favContacts.length, 1);

      // Cancelling the picker adds nothing.
      fake.nextPick = null;
      await t.tap(find.byKey(const Key('contactAdd')));
      await t.pumpAndSettle();
      expect(fake.cfg.favContacts.length, 1);

      await t.tap(find.byKey(const Key('contactDelete_0')));
      await t.pump();
      expect(fake.cfg.favContacts, isEmpty);
    });

    testWidgets('stops at the limit', (t) async {
      final (c, fake) = await _controller();
      await _show(t, ContactsScreen(controller: c));
      for (var i = 0; i < maxFavContacts; i++) {
        fake.nextPick = FavContact('P$i', '+1000000000$i');
        await t.tap(find.byKey(const Key('contactAdd')));
        await t.pumpAndSettle();
      }
      expect(fake.cfg.favContacts.length, maxFavContacts);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('contactAdd'))).onPressed,
        isNull,
      );
    });
  });

  group('hobbies', () {
    List<String> names(FakePlatform f) => [
      for (final h in f.cfg.hobbies) h.name,
    ];

    testWidgets('quick picks toggle, and your own can be added with a name', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, HobbiesScreen(controller: c));
      expect(find.byKey(const Key('hobbiesEmpty')), findsOneWidget);

      await t.tap(find.byKey(const Key('hobby_driving')));
      await t.tap(find.byKey(const Key('hobby_drawing')));
      await t.pump();
      expect(names(fake), ['Driving', 'Drawing']);

      await t.tap(find.byKey(const Key('hobbyNew')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('hobbyName')), 'Gardening');
      await t.pump(); // let the Save button see the new text
      await t.tap(find.byKey(const Key('hobbySave')));
      await t.pumpAndSettle();
      expect(names(fake), ['Driving', 'Drawing', 'Gardening']);
      expect(fake.cfg.hobbies.last.image, isEmpty);

      await t.tap(find.byKey(const Key('hobby_driving'))); // toggles off
      await t.pump();
      expect(names(fake), ['Drawing', 'Gardening']);
    });

    testWidgets('a hobby can have its own picture, changed and removed', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, HobbiesScreen(controller: c));

      await t.tap(find.byKey(const Key('hobbyNew')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('hobbyName')), 'Pottery');
      await t.pump(); // let the Save button see the new text
      await t.tap(find.byKey(const Key('hobbyPhotoPick')));
      await t.pumpAndSettle();
      expect(fake.lastHobbyImageSource, '/tmp/picked.jpg');
      await t.tap(find.byKey(const Key('hobbySave')));
      await t.pumpAndSettle();
      expect(
        fake.cfg.hobbies.single,
        const Hobby('Pottery', '/files/hobby_1.jpg'),
      );
      expect(find.byKey(const Key('hobbyPhoto')), findsOneWidget);

      // Edit: rename, then remove the picture.
      await t.tap(find.byKey(const Key('hobbyRow_0')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('hobbyName')), 'Clay');
      await t.pump(); // let the Save button see the new text
      await t.tap(find.byKey(const Key('hobbyPhotoRemove')));
      await t.pump();
      await t.tap(find.byKey(const Key('hobbySave')));
      await t.pumpAndSettle();
      expect(fake.cfg.hobbies.single, const Hobby('Clay'));
      expect(find.byKey(const Key('hobbyPhoto')), findsNothing);
    });

    testWidgets('a name already used is refused', (t) async {
      final (c, fake) = await _controller();
      await _show(t, HobbiesScreen(controller: c));
      await t.tap(find.byKey(const Key('hobby_games')));
      await t.pump();
      await t.tap(find.byKey(const Key('hobbyNew')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('hobbyName')), 'games');
      await t.pump(); // let the Save button see the new text
      await t.tap(find.byKey(const Key('hobbySave')));
      await t.pumpAndSettle();
      expect(names(fake), ['Games']);
      expect(find.textContaining('already in your list'), findsOneWidget);
    });

    testWidgets('ideas can be added and then disappear from the ideas', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, HobbiesScreen(controller: c));
      expect(find.text('🤸 Stretching'), findsOneWidget);
      await t.tap(find.byKey(const Key('idea_stretching')));
      await t.pump();
      expect(names(fake), ['Stretching']);
      expect(find.byKey(const Key('idea_stretching')), findsNothing);
      // Multi-word ideas work too.
      await t.tap(find.byKey(const Key('idea_learn_a_language')));
      await t.pump();
      expect(names(fake), ['Stretching', 'Learn a language']);
    });

    testWidgets('stops at the limit and old plain-name saves still load', (
      t,
    ) async {
      final (c, fake) = await _controller();
      await _show(t, HobbiesScreen(controller: c));
      for (final e in hobbyPresets.keys) {
        await t.tap(find.byKey(Key('hobby_${e.toLowerCase()}')));
        await t.pump();
      }
      expect(fake.cfg.hobbies.length, maxHobbies);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('hobbyNew'))).onPressed,
        isNull,
      );
      expect(Hobby.fromAny('Reading'), const Hobby('Reading'));
      expect(
        Hobby.fromAny({'name': 'Chess', 'image': '/x.jpg'}),
        const Hobby('Chess', '/x.jpg'),
      );
    });
  });

  group('pause screen', () {
    Future<void> pause(
      WidgetTester t,
      PauseRequest r, {
      void Function(String)? onLeave,
      VoidCallback? onGoBack,
    }) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: PauseScreen(
            request: r,
            palette: PausePalette.mindful,
            onGoBack: onGoBack ?? () {},
            onContinue: (_) {},
            onLeave: onLeave,
            random: math.Random(1),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('Call shows up to three of your people; tapping one leaves', (
      t,
    ) async {
      String? left;
      await pause(
        t,
        PauseRequest(
          pkg: 'x',
          label: 'Instagram',
          style: 'call',
          seconds: 10,
          contacts: [
            FavContact('Mum', '1'),
            FavContact('Sam', '2'),
            FavContact('Ana', '3'),
            FavContact('Bob', '4'),
          ],
        ),
        onLeave: (r) => left = r,
      );
      expect(find.text('Call someone'), findsOneWidget);
      expect(find.byType(InkWell), findsWidgets);
      expect(find.text('Call'), findsNWidgets(3));
      await t.tap(find.byKey(const Key('actionRow_0')));
      expect(left, 'call'); // the person's name is not stored with the event
    });

    testWidgets('Hobby suggests your hobbies; choosing one leaves with it', (
      t,
    ) async {
      String? left;
      await pause(
        t,
        PauseRequest(
          pkg: 'x',
          label: 'Instagram',
          style: 'hobby',
          seconds: 10,
          hobbies: [Hobby('Drawing')],
        ),
        onLeave: (r) => left = r,
      );
      expect(find.text('Do something you love'), findsOneWidget);
      expect(find.text('Drawing'), findsOneWidget);
      expect(find.text('🎨'), findsOneWidget);
      await t.tap(find.byKey(const Key('actionRow_0')));
      expect(left, 'hobby:Drawing');
    });

    testWidgets('without an onLeave handler a choice behaves like Go back', (
      t,
    ) async {
      var back = 0;
      await pause(
        t,
        PauseRequest(
          pkg: 'x',
          label: 'Instagram',
          style: 'hobby',
          seconds: 10,
          hobbies: [Hobby('Games')],
        ),
        onGoBack: () => back++,
      );
      await t.tap(find.byKey(const Key('actionRow_0')));
      expect(back, 1);
    });

    testWidgets(
      'with nothing set up, Call says so instead of showing nothing',
      (t) async {
        await pause(
          t,
          PauseRequest(
            pkg: 'x',
            label: 'Instagram',
            style: 'call',
            seconds: 10,
          ),
        );
        expect(find.text('Add people to call in Open Pause.'), findsOneWidget);
      },
    );

    testWidgets('Quote uses your own quotes, only yours when asked', (t) async {
      await pause(
        t,
        PauseRequest(
          pkg: 'x',
          label: 'Instagram',
          style: 'quote',
          seconds: 10,
          ownQuotes: ['Mine only.'],
          onlyOwnQuotes: true,
        ),
      );
      expect(find.text('“Mine only.”'), findsOneWidget);
    });
  });
}
