import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;
import 'package:tessera/core/app.dart';
import 'package:tessera/core/card.dart';
import 'package:tessera/core/model.dart';
import 'package:tessera/core/phone.dart';
import 'package:tessera/main.dart';

import 'samples.dart';

/// Pictures for a person to look at: flutter test --update-goldens --dart-define=PICTURES=true
const pictures = bool.fromEnvironment('PICTURES');

class World {
  World(this.t, {this.now});
  final WidgetTester t;
  DateTime? now;
  final calls = <MethodCall>[];
  final answers = <String, Object?>{};
  late final AppModel app = AppModel(
    Phone()
      ..state = 'on'
      ..canShare = true,
    clock: () => now ?? DateTime(2026, 12, 26, 20, 5),
  );

  List<String> get acts => [
    for (final c in calls)
      if (c.method == 'act') (c.arguments as Map)['type'] as String,
  ];

  Future<void> start({Size size = const Size(400, 860), double text = 1, bool motion = false}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tessera'), (c) async {
      calls.add(c);
      return answers[c.method == 'act' ? (c.arguments as Map)['type'] : c.method];
    });
    app.settings.motion = motion;
    t.view
      ..devicePixelRatio = pictures ? 2 : 1
      ..physicalSize = size * t.view.devicePixelRatio
      ..padding = FakeViewPadding(top: 34 * t.view.devicePixelRatio, bottom: 20 * t.view.devicePixelRatio);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(TesseraApp(model: app));
    await t.pumpAndSettle();
  }

  Future<void> touch(Map m, {bool outside = false}) async {
    app.phone.handle(MethodCall('card', {...m, 'outside': outside}));
    await t.pumpAndSettle();
  }

  Future<void> tap(String text) async {
    final f = find.text(text).hitTestable();
    if (f.evaluate().isEmpty) await t.scrollUntilVisible(find.text(text), 120, scrollable: find.byType(Scrollable).hitTestable().first);
    await t.pumpAndSettle();
    await t.tap(find.text(text).hitTestable().last);
    await t.pumpAndSettle();
  }

  Future<void> label(String l) async {
    await t.tap(find.bySemanticsLabel(l).hitTestable().last);
    await t.pumpAndSettle();
  }

  Future<void> picture(String name) async {
    if (pictures) await expectLater(find.byType(TesseraApp), matchesGoldenFile('pictures/$name.png'));
  }

  SavedCard card(Map m, String name, {int? palette, int days = 0}) {
    final c = app.keep(CardRead(m, app.now()), name)..palette = palette;
    return c;
  }

  void fill() {
    card(skiPass, 'Zermatt ski pass', palette: 5);
    card(ntag, 'Guest Wi-Fi', palette: 2);
    card(suica, 'Tokyo', palette: 7);
    card(closedBank, 'Closed bank card', palette: 1).job = [Step('clock')];
    card(swiss, 'Old SwissPass', palette: 0)
      ..note = 'Ran out in March. Lies on the bedside table now.'
      ..pinned = true
      ..touches = 41
      ..job = [
        Step('quiet', {'to': 'on'}, 1),
        Step('alarm', {'hour': 6, 'minute': 45, 'label': ''}, 1),
        Step('quiet', {'to': 'off'}, 2),
        Step('torch', {'to': 'off'}, 0, 21 * 60, 6 * 60),
      ];
    for (final (h, m) in [(9, skiPass), (7, suica), (1, swiss)]) {
      final r = CardRead(m, app.now().subtract(Duration(hours: h)));
      app.history.insert(0, Touch(r.time, r.key, r.title, r.purse?.balance?.toString() ?? r.subtitle));
    }
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, file) in [('Hanken', 'HankenGrotesk'), ('Bricolage', 'BricolageGrotesque')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.view(b.buffer)))).load();
  });

  for (final (name, size, text) in [
    ('small with large text', const Size(320, 640), 1.5),
    ('phone', const Size(400, 860), 1.0),
    ('tablet', const Size(1100, 800), 1.0),
  ]) {
    testWidgets('every page fits: $name', (t) async {
      final w = World(t)..fill();
      await w.start(size: size, text: text);
      final p = name.split(' ').first;
      await w.picture('$p-touch');
      for (final tab in ['Cards', 'Make', 'Settings']) {
        await w.label(tab);
        await w.picture('$p-${tab.toLowerCase()}');
        final list = find.byType(ListView).hitTestable();
        await t.fling(list.last, const Offset(0, -900), 2000);
        await t.pumpAndSettle();
        await w.picture('$p-${tab.toLowerCase()}-end');
      }
      for (final (n, m) in [('swiss', swiss), ('ntag', ntag), ('bank', closedBank), ('tmoney', tmoney), ('suica', suica), ('ski', skiPass)]) {
        w.app.cards.where((c) => c.key == CardRead(m, DateTime(2026)).key && c.key != 'x').forEach((c) => c.job = n == 'swiss' ? c.job : []);
        if (n == 'swiss') {
          await w.touch(swiss);
          await w.picture('$p-run');
          await t.pump(const Duration(seconds: 2));
          await t.pumpAndSettle();
          await w.label('Cards');
          await t.drag(find.byType(ListView).hitTestable().last, const Offset(0, 2000));
          await t.pumpAndSettle();
          await t.tapAt(t.getTopLeft(find.byType(ListView).hitTestable().last) + Offset(size.width / 2, size.width > 700 ? 250 : 180));
          await t.pumpAndSettle();
        } else {
          await w.touch(m);
        }
        await w.picture('$p-card-$n');
        await t.fling(find.byType(ListView).hitTestable().last, const Offset(0, -1500), 3000);
        await t.pumpAndSettle();
        await w.picture('$p-card-$n-end');
      }
    });
  }

  testWidgets('dark and black', (t) async {
    final w = World(t)..fill();
    w.app.settings.look = 'dark';
    await w.start();
    await w.picture('dark-touch');
    await w.label('Cards');
    await w.picture('dark-cards');
    w.app.setting((s) => s.look = 'black');
    await t.pumpAndSettle();
    await w.touch(suica);
    await w.picture('black-card');
  });

  testWidgets('a first card: touched, given a job, and doing it from outside the app', (t) async {
    final w = World(t);
    await w.start();
    expect(find.textContaining('expired or was closed'), findsOneWidget);
    await w.label('Cards');
    await w.picture('phone-cards-empty');
    await w.label('Touch');
    await w.touch(swiss);
    expect(find.text('Keep it'), findsOneWidget);
    expect(w.app.cards, isEmpty);
    await w.tap('Give it a job');
    await w.picture('phone-job-empty');
    await w.tap('Bedside');
    await w.tap('Add a step');
    await w.picture('phone-job-steps');
    await w.tap('Torch');
    await w.picture('phone-job-torch');
    await w.tap('Off');
    await w.tap('2nd');
    await w.tap('Add');
    await w.picture('phone-job');
    final card = w.app.cards.single;
    expect(card.job.map((s) => (s.type, s.turn)), [('quiet', 1), ('alarm', 1), ('quiet', 2), ('torch', 2)]);
    expect(card.job.last.with_['to'], 'off');
    await w.label('Back');
    await w.label('Back');

    w.calls.clear();
    await w.touch(swiss, outside: true);
    expect(w.acts, ['quiet', 'alarm']);
    expect(find.text('Do Not Disturb on'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1400));
    await t.pumpAndSettle();
    expect(w.calls.map((c) => c.method), contains('leave'));
    expect(find.text('Do Not Disturb on'), findsNothing);
    w.calls.clear();
    await w.touch(swiss, outside: true);
    expect(w.acts, ['quiet', 'torch']);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(card.turn, 2);
    expect(card.touches, 3);
  });

  testWidgets('a step that fails says why and stays on the screen', (t) async {
    final w = World(t);
    w.card(swiss, 'Badge').job = [
      Step('quiet', {'to': 'on'}),
      Step('copy', {'text': 'x'}),
    ];
    w.answers['quiet'] = 'permission';
    await w.start();
    await w.touch(swiss, outside: true);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Allow Tessera in the list, then touch again'), findsOneWidget);
    expect(w.acts, ['quiet', 'copy']);
    expect(w.calls.map((c) => c.method), isNot(contains('leave')));
    await w.picture('phone-run-wrong');
  });

  testWidgets('trying a job out does not use up a turn or go away', (t) async {
    final w = World(t);
    final c = w.card(swiss, 'Badge')
      ..job = [
        Step('torch', {'to': 'on'}, 1),
        Step('torch', {'to': 'off'}, 2),
      ];
    await w.start();
    await w.label('Cards');
    await t.tapAt(const Offset(200, 220));
    await t.pumpAndSettle();
    await w.tap('Try it');
    await t.pump(const Duration(seconds: 2));
    expect(w.acts, ['torch']);
    expect((c.turn, c.touches), (0, 1));
    await w.tap('Close');
    expect(find.text('Try it'), findsOneWidget);
  });

  testWidgets('asking first', (t) async {
    final w = World(t);
    w.card(swiss, 'Badge').job = [
      Step('torch', {'to': 'toggle'}),
    ];
    await w.start();
    w.app.setting((s) => s.askFirst = true);
    await w.touch(swiss);
    expect(w.acts, isEmpty);
    await w.tap('Run');
    expect(w.acts, ['torch']);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
  });

  testWidgets('hours: in, out, exported', (t) async {
    final w = World(t, now: DateTime(2026, 12, 22, 8, 2));
    final c = w.card(closedBank, 'Work')..job = [Step('clock')];
    await w.start();
    await w.touch(closedBank);
    expect(find.text('Started at 08:02'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    // The same card with the new serial number that it makes up each time.
    w.now = DateTime(2026, 12, 22, 16, 47);
    await w.touch({...closedBank, 'id': '08112233'});
    expect(find.text('Stopped after 8 h 45 min'), findsOneWidget);
    await w.tap('See the card');
    await t.scrollUntilVisible(find.text('Export'), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await w.picture('phone-hours');
    await w.tap('Export');
    expect((w.calls.last.arguments as Map)['text'], contains('2026-12-22 08:02,2026-12-22 16:47,8.75'));
    expect(c.shifts, hasLength(1));
  });

  testWidgets('writing: the message, the lock, and what went wrong', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Wi-Fi');
    await t.enterText(find.byType(TextField).first, 'Alpenblick');
    await t.enterText(find.byType(TextField).last, 'edelweiss');
    await t.pumpAndSettle();
    expect(find.textContaining('Fits on any tag'), findsOneWidget);
    await w.picture('phone-make-wifi');
    await w.tap('Write to a tag');
    await w.picture('phone-order');
    final order = w.calls.lastWhere((c) => c.method == 'order').arguments as Map;
    expect((order['op'], order['lock'], (order['bytes'] as Uint8List).isNotEmpty), ('write', false, true));
    w.app.phone.handle(const MethodCall('written', {'ok': false, 'why': 'readonly'}));
    await t.pumpAndSettle();
    expect(find.text('This tag is locked'), findsOneWidget);
    w.app.phone.handle(const MethodCall('written', {'ok': true}));
    await t.pumpAndSettle();
    expect(find.text('Written'), findsOneWidget);
    await w.picture('phone-order-done');
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('Written'), findsNothing);
    expect(w.calls.lastWhere((c) => c.method == 'order').arguments, isNull);
    // A lock is asked about before anything is written.
    w.calls.clear();
    await w.tap('Lock after writing');
    await w.tap('Write to a tag');
    expect(find.text('Lock it for good?'), findsOneWidget);
    await w.tap('Cancel');
    expect(w.calls.where((c) => c.method == 'order'), isEmpty);
  });

  testWidgets('sharing makes the phone a tag, and only until it is closed', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Text');
    await t.enterText(find.byType(TextField).first, 'Hello');
    await t.pumpAndSettle();
    await w.tap('Share from this phone');
    expect(w.calls.last.arguments, isNotNull);
    w.app.phone.handle(const MethodCall('shared'));
    await t.pumpAndSettle();
    expect(find.text('Read by the other phone'), findsOneWidget);
    await w.tap('Stop sharing');
    expect((w.calls.last.method, w.calls.last.arguments), ('share', null));
  });

  testWidgets('copying a tag hands its message on', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Copy a tag');
    await w.touch(ntag);
    final order = w.calls.lastWhere((c) => c.method == 'order').arguments as Map;
    expect(order['bytes'], CardRead(ntag, DateTime(2026)).message);
    expect(w.app.history, isEmpty);
    await w.tap('Cancel');
  });

  testWidgets('a card that lies near does not interrupt someone who is typing', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Text');
    await t.enterText(find.byType(TextField).first, 'Half a sentence');
    await w.touch(ntag);
    expect(find.text('Half a sentence'), findsOneWidget);
    expect(w.app.history, isEmpty);
  });

  testWidgets('removing a card can be undone', (t) async {
    final w = World(t);
    w.card(skiPass, 'Ski pass');
    await w.start();
    await w.touch(skiPass);
    await w.label('More');
    await w.tap('Remove from my cards');
    expect(w.app.cards, isEmpty);
    await w.tap('Undo');
    expect(w.app.cards.single.name, 'Ski pass');
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
  });

  testWidgets('editing and turning a card', (t) async {
    final w = World(t);
    w.card(swiss, 'Ski pass');
    await w.start();
    await w.touch(swiss);
    await w.label('Edit the card');
    await t.enterText(find.byType(TextField).first, 'Bedside');
    await w.label('Teal');
    await w.picture('phone-edit');
    await w.tap('Done');
    expect((w.app.cards.single.name, w.app.cards.single.palette), ('Bedside', 5));
    await t.tapAt(const Offset(200, 200));
    await t.pumpAndSettle();
    expect(find.text('04 51 24 92 B2 3A 80'), findsWidgets);
    await w.picture('phone-back');
  });

  testWidgets('NFC off, and no NFC at all', (t) async {
    final w = World(t);
    await w.start();
    w.app.phone.handle(const MethodCall('state', 'off'));
    w.app.changed();
    await t.pumpAndSettle();
    await w.tap('Open the settings');
    expect(w.calls.last.method, 'nfcSettings');
    await w.picture('phone-off');
    w.app.phone.handle(const MethodCall('state', 'none'));
    w.app.changed();
    await t.pumpAndSettle();
    expect(find.text('No NFC here'), findsOneWidget);
  });

  testWidgets('settings reach the phone', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Settings');
    await w.tap('Dark');
    expect(w.app.settings.look, 'dark');
    await w.tap('Answer cards from outside the app');
    expect((w.calls.last.arguments as Map)['background'], isFalse);
  });

  testWidgets('in motion: the picture lays itself and comes to rest', (t) async {
    final w = World(t);
    await t.pumpWidget(const SizedBox());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tessera'), (c) async => null);
    t.view
      ..devicePixelRatio = pictures ? 2 : 1
      ..physicalSize = const Size(400, 860) * t.view.devicePixelRatio;
    addTearDown(t.view.reset);
    await t.pumpWidget(TesseraApp(model: w.app));
    await t.pump(const Duration(milliseconds: 700));
    await w.picture('motion-0');
    w.app.phone.handle(const MethodCall('touch'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    await w.picture('motion-1');
    w.app.phone.handle(
      const MethodCall('card', {
        'id': '04512492b23a80',
        'techs': ['NfcA'],
        'sak': 0,
      }),
    );
    await t.pump();
    for (var i = 2; i < 7; i++) {
      await t.pump(const Duration(milliseconds: 180));
      await w.picture('motion-$i');
    }
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Keep it'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
