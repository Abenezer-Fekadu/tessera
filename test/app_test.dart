import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;
import 'package:tessera/core/app.dart';
import 'package:tessera/core/card.dart';
import 'package:tessera/core/model.dart';
import 'package:tessera/core/phone.dart';
import 'package:tessera/core/updates.dart';
import 'package:tessera/main.dart';
import 'package:tessera/screens/make.dart';
import 'package:tessera/screens/settings.dart';
import 'package:tessera/screens/touch.dart';
import 'package:tessera/screens/wallet.dart';

import 'samples.dart';

/// Pictures for a person to look at: flutter test --update-goldens --dart-define=PICTURES=true
const pictures = bool.fromEnvironment('PICTURES');

/// Every test runs twice: still, and with everything moving, which is how the app comes.
bool moving = false;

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

  Future<void> start({Size size = const Size(400, 860), double text = 1, bool? motion}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tessera'), (c) async {
      calls.add(c);
      return answers[c.method == 'act' ? (c.arguments as Map)['type'] : c.method];
    });
    app.settings.motion = moves = motion ?? moving;
    t.view
      ..devicePixelRatio = pictures ? 2 : 1
      ..physicalSize = size * t.view.devicePixelRatio
      ..padding = FakeViewPadding(top: 34 * t.view.devicePixelRatio, bottom: 20 * t.view.devicePixelRatio);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(TesseraApp(model: app));
    await settle();
  }

  bool moves = false;

  /// Until nothing moves. With movement on something always does, so then it is long enough for every transition.
  Future<void> settle() async {
    if (!moves) {
      await t.pumpAndSettle();
      return;
    }
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> touch(Map m, {bool outside = false}) async {
    app.phone.handle(MethodCall('card', {...m, 'outside': outside}));
    await settle();
  }

  Future<void> tap(String text) async {
    if (find.text(text).hitTestable().evaluate().isEmpty) {
      await t.scrollUntilVisible(find.text(text), 120, scrollable: find.byType(Scrollable).hitTestable().first);
      await settle();
    }
    await t.tap(find.text(text).hitTestable().last);
    await settle();
  }

  Future<void> label(String l) async {
    await t.tap(find.bySemanticsLabel(l).hitTestable().last);
    await settle();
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

  tearDownAll(() => moving = false);

  void both(String name, Future<void> Function(WidgetTester) body) {
    for (final m in [false, true]) {
      testWidgets('$name${m ? ', in motion' : ''}', (t) async {
        moving = m;
        await body(t);
        // Closes what is open and lets the timers of the page run out.
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 8));
      });
    }
  }

  for (final (name, size, text) in [
    ('small with large text', const Size(320, 640), 1.5),
    ('phone', const Size(400, 860), 1.0),
    ('tablet', const Size(1100, 800), 1.0),
  ]) {
    both('every page fits: $name', (t) async {
      final w = World(t)..fill();
      await w.start(size: size, text: text);
      final p = name.split(' ').first;
      await w.picture('$p-touch');
      for (final tab in ['Cards', 'Make', 'Settings']) {
        await w.label(tab);
        await w.picture('$p-${tab.toLowerCase()}');
        final list = find.byType(ListView).hitTestable();
        await t.fling(list.last, const Offset(0, -900), 2000);
        await w.settle();
        await w.picture('$p-${tab.toLowerCase()}-end');
      }
      for (final (n, m) in [('swiss', swiss), ('ntag', ntag), ('bank', closedBank), ('tmoney', tmoney), ('suica', suica), ('ski', skiPass)]) {
        w.app.cards.where((c) => c.key == CardRead(m, DateTime(2026)).key && c.key != 'x').forEach((c) => c.job = n == 'swiss' ? c.job : []);
        if (n == 'swiss') {
          await w.touch(swiss);
          await w.picture('$p-run');
          await t.pump(const Duration(seconds: 2));
          await w.settle();
          await w.label('Cards');
          await t.drag(find.byType(ListView).hitTestable().last, const Offset(0, 2000));
          await w.settle();
          await t.tapAt(t.getTopLeft(find.byType(ListView).hitTestable().last) + Offset(size.width / 2, size.width > 700 ? 250 : 180));
          await w.settle();
        } else {
          await w.touch(m);
        }
        await w.picture('$p-card-$n');
        await t.fling(find.byType(ListView).hitTestable().last, const Offset(0, -1500), 3000);
        await w.settle();
        await w.picture('$p-card-$n-end');
      }
    });
  }

  both('dark and black', (t) async {
    final w = World(t)..fill();
    w.app.settings.look = 'dark';
    await w.start();
    await w.picture('dark-touch');
    await w.label('Cards');
    await w.picture('dark-cards');
    w.app.setting((s) => s.look = 'black');
    await w.settle();
    await w.touch(suica);
    await w.picture('black-card');
  });

  both('a first card: touched, given a job, and doing it from outside the app', (t) async {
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
    await w.settle();
    expect(w.calls.map((c) => c.method), contains('leave'));
    expect(find.text('Do Not Disturb on'), findsNothing);
    w.calls.clear();
    await w.touch(swiss, outside: true);
    expect(w.acts, ['quiet', 'torch']);
    await t.pump(const Duration(seconds: 2));
    await w.settle();
    expect(card.turn, 2);
    expect(card.touches, 3);
  });

  both('a step that fails says why and stays on the screen', (t) async {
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

  both('trying a job out does not use up a turn or go away', (t) async {
    final w = World(t);
    final c = w.card(swiss, 'Badge')
      ..job = [
        Step('torch', {'to': 'on'}, 1),
        Step('torch', {'to': 'off'}, 2),
      ];
    await w.start();
    await w.label('Cards');
    await t.tapAt(const Offset(200, 220));
    await w.settle();
    await w.tap('Try it');
    await t.pump(const Duration(seconds: 2));
    expect(w.acts, ['torch']);
    expect((c.turn, c.touches), (0, 1));
    await w.tap('Close');
    expect(find.text('Try it'), findsOneWidget);
  });

  both('asking first', (t) async {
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
    await w.settle();
  });

  both('hours: in, out, exported', (t) async {
    final w = World(t, now: DateTime(2026, 12, 22, 8, 2));
    final c = w.card(closedBank, 'Work')..job = [Step('clock')];
    await w.start();
    await w.touch(closedBank);
    expect(find.text('Started at 08:02'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await w.settle();
    // The same card with the new serial number that it makes up each time.
    w.now = DateTime(2026, 12, 22, 16, 47);
    await w.touch({...closedBank, 'id': '08112233'});
    expect(find.text('Stopped after 8 h 45 min'), findsOneWidget);
    await w.tap('See the card');
    await t.scrollUntilVisible(find.text('Export'), 200, scrollable: find.byType(Scrollable).first);
    await w.settle();
    await w.picture('phone-hours');
    await w.tap('Export');
    expect((w.calls.last.arguments as Map)['text'], contains('2026-12-22 08:02,2026-12-22 16:47,8.75'));
    expect(c.shifts, hasLength(1));
  });

  both('writing: the message, the lock, and what went wrong', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Wi-Fi');
    await t.enterText(find.byType(TextField).first, 'Alpenblick');
    await t.enterText(find.byType(TextField).last, 'edelweiss');
    await w.settle();
    expect(find.textContaining('Fits on any tag'), findsOneWidget);
    await w.picture('phone-make-wifi');
    await w.tap('Write to a tag');
    await w.picture('phone-order');
    final order = w.calls.lastWhere((c) => c.method == 'order').arguments as Map;
    expect((order['op'], order['lock'], (order['bytes'] as Uint8List).isNotEmpty), ('write', false, true));
    w.app.phone.handle(const MethodCall('written', {'ok': false, 'why': 'readonly'}));
    await w.settle();
    expect(find.text('This tag is locked'), findsOneWidget);
    w.app.phone.handle(const MethodCall('written', {'ok': true}));
    await w.settle();
    expect(find.text('Written'), findsOneWidget);
    await w.picture('phone-order-done');
    await t.pump(const Duration(seconds: 2));
    await w.settle();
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

  both('the free memory of an old card: asked first, then only that card', (t) async {
    final w = World(t);
    await w.start();
    await w.touch(openCard);
    await w.picture('phone-room');
    await w.tap('Use its free memory');
    expect(find.text('Use the free memory?'), findsOneWidget);
    await w.tap('Go on');
    await w.picture('phone-put');
    await w.tap('Text');
    await t.enterText(find.byType(TextField).first, 'If found, call me');
    await w.settle();
    expect(find.text('Lock after writing'), findsNothing);
    await w.tap('Write on this card');
    final order = w.calls.lastWhere((c) => c.method == 'order').arguments as Map;
    expect((order['only'], order['area'], order['lock']), (openCard['id'], true, false));
    w.app.phone.handle(const MethodCall('written', {'ok': false, 'why': 'other'}));
    await w.settle();
    expect(find.text('That is another card'), findsOneWidget);
    await w.tap('Cancel');
  });

  both('a bank card: what it cannot do, and what it can', (t) async {
    final w = World(t);
    await w.start();
    await w.touch(closedBank);
    await t.scrollUntilVisible(find.text('Only the bank can change it'), 120, scrollable: find.byType(Scrollable).hitTestable().first);
    await w.settle();
    await w.picture('phone-bank-chip');
    await t.drag(find.byType(ListView).hitTestable().last, const Offset(0, 2000));
    await w.settle();
    await w.tap('Give it a job');
    await w.picture('phone-bank-job');
    await w.tap('Its bank');
    await w.picture('phone-banks');
    await t.enterText(find.byType(TextField).first, 'awa');
    await w.settle();
    await w.tap('Awash Bank');
    await w.tap('Awash menu');
    expect(find.text('Dial *901#'), findsOneWidget);
    await w.label('Back');
    final card = w.app.cards.single;
    expect((card.name, card.bank, card.bankCode), ('Awash', 'awash', '*901#'));
    await w.touch(closedBank, outside: true);
    expect(w.acts, ['call']);
    expect((w.calls.lastWhere((c) => c.method == 'act').arguments as Map)['with'], {'number': '*901#'});
  });

  both('a bank is set up by hand: its code, its app, by touch', (t) async {
    final w = World(t);
    w.answers['apps'] = [
      {'package': 'et.zemen', 'name': 'Zemen Mobile', 'icon': null},
    ];
    final c = w.card(closedBank, 'My old one');
    await w.start();
    await w.touch(closedBank);
    await w.tap('Which bank is it from?');
    await t.enterText(find.byType(TextField).first, 'zemen');
    await w.settle();
    await w.tap('Zemen Bank');
    expect((c.name, c.bankCode), ('My old one', ''));
    await w.tap('Add its code');
    await t.enterText(find.byType(TextField).first, 'hello');
    await w.settle();
    await w.tap('Save');
    expect(c.bankCode, '');
    await t.enterText(find.byType(TextField).first, '*123#');
    await w.settle();
    await w.tap('Save');
    await w.tap('Choose its app');
    await w.tap('Zemen Mobile');
    await w.picture('phone-bank-set');
    await w.tap('Zemen menu by touch');
    expect(c.job.single.with_, {'number': '*123#'});
    await w.tap('Zemen app by touch');
    expect(c.job.single.with_, {'package': 'et.zemen', 'name': 'Zemen Mobile'});
    final again = SavedCard.fromJson(c.toJson());
    expect((again.bank, again.bankCode, again.bankApp), ('zemen', '*123#', c.bankApp));
    await t.pump(const Duration(seconds: 5));
    await w.settle();
  });

  both('updates: found, fetched, installed', (t) async {
    final w = World(t);
    await w.start();
    final u = w.app.updates;
    w.app.phone
      ..version = '1.1.0'
      ..build = 3
      ..cache = '/nowhere';
    await w.label('Settings');
    await w.tap('Updates');
    await w.picture('phone-updates');
    u
      ..next = Release(version: '1.2.0', notes: const ['Something new'], date: DateTime(2026, 12, 25), size: 34000000)
      ..state = UpdateState.found;
    w.app.changed();
    await w.settle();
    expect(find.text('1.2.0 is there, 34 MB'), findsWidgets);
    expect(find.text('Something new'), findsOneWidget);
    u
      ..state = UpdateState.loading
      ..progress = .4;
    w.app.changed();
    await w.settle();
    await w.picture('phone-updates-loading');
    u.state = UpdateState.ready;
    w.app.changed();
    await w.settle();
    w.answers['install'] = 'permission';
    await w.tap('Install');
    expect(find.textContaining('Allow Tessera to install'), findsWidgets);
    w.answers['install'] = null;
    await w.tap('Install');
    expect((w.calls.last.method, (w.calls.last.arguments as Map)['quietly']), ('install', false));
    w.app.phone.handle(const MethodCall('installed', ''));
    await w.settle();
    expect(find.text('Install'), findsOneWidget);
    await w.label('Back');
    await w.label('Touch');
    await w.picture('phone-touch-update');
    expect(find.text('Tessera 1.2.0'), findsOneWidget);
    // Nobody is disturbed: Android is only asked for what it does without a question.
    w.app.left();
    expect((w.calls.last.method, (w.calls.last.arguments as Map)['quietly']), ('install', true));
    w.calls.clear();
    w.app.settings.autoUpdate = false;
    w.app.left();
    expect(w.calls, isEmpty);
  });

  both('counting, saying and showing', (t) async {
    final w = World(t);
    final c = w.card(swiss, 'Pills')
      ..job = [
        Step('count'),
        Step('say', {'text': 'Number {count} today'}),
        Step('show', {'text': 'With water, after food'}),
      ];
    await w.start();
    await w.touch(swiss, outside: true);
    expect((w.calls.lastWhere((c) => c.method == 'act').arguments as Map)['with'], {'text': 'Number 1 today'});
    expect(find.text('Counted. 1 today'), findsOneWidget);
    expect(find.text('Said “Number 1 today”'), findsOneWidget);
    // A note stays until it is closed.
    await t.pump(const Duration(seconds: 4));
    await w.settle();
    expect(find.text('With water, after food'), findsOneWidget);
    await w.picture('phone-note');
    await w.tap('See the card');
    expect(find.text('Counted'), findsOneWidget);
    await w.picture('phone-counted');
    expect(c.counts, hasLength(1));
  });

  both('silent cards are explained', (t) async {
    final w = World(t);
    await w.start();
    await w.tap('Nothing happens?');
    await w.picture('phone-help');
    expect(find.textContaining('four waves'), findsOneWidget);
    await w.tap('Close');
  });

  both('sharing makes the phone a tag, and only until it is closed', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Text');
    await t.enterText(find.byType(TextField).first, 'Hello');
    await w.settle();
    await w.tap('Share from this phone');
    expect(w.calls.last.arguments, isNotNull);
    w.app.phone.handle(const MethodCall('shared'));
    await w.settle();
    expect(find.text('Read by the other phone'), findsOneWidget);
    await w.tap('Stop sharing');
    expect((w.calls.last.method, w.calls.last.arguments), ('share', null));
  });

  both('copying a tag hands its message on', (t) async {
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

  both('a card that lies near does not interrupt someone who is typing', (t) async {
    final w = World(t);
    await w.start();
    await w.label('Make');
    await w.tap('Text');
    await t.enterText(find.byType(TextField).first, 'Half a sentence');
    await w.touch(ntag);
    expect(find.text('Half a sentence'), findsOneWidget);
    expect(w.app.history, isEmpty);
  });

  both('removing a card can be undone', (t) async {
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
    await w.settle();
  });

  both('editing and turning a card', (t) async {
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
    await w.settle();
    expect(find.text('04 51 24 92 B2 3A 80'), findsWidgets);
    await w.picture('phone-back');
  });

  both('NFC off, and no NFC at all', (t) async {
    final w = World(t);
    await w.start();
    w.app.phone.handle(const MethodCall('state', 'off'));
    w.app.changed();
    await w.settle();
    await w.tap('Open the settings');
    expect(w.calls.last.method, 'nfcSettings');
    await w.picture('phone-off');
    w.app.phone.handle(const MethodCall('state', 'none'));
    w.app.changed();
    await w.settle();
    expect(find.text('No NFC here'), findsOneWidget);
  });

  both('settings reach the phone', (t) async {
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

  testWidgets('from any tab to any other: one page at a time, and it answers', (t) async {
    final w = World(t)..fill();
    await w.start(motion: true);
    const tabs = ['Touch', 'Cards', 'Make', 'Settings'];
    for (final from in tabs) {
      for (final to in tabs) {
        await w.label(from);
        await w.label(to);
        if (from != to) await w.picture('tabs-$from-$to');
        final shown = [
          if (find.byType(TouchTab).evaluate().isNotEmpty) 'Touch',
          if (find.byType(WalletTab).evaluate().isNotEmpty) 'Cards',
          if (find.byType(MakeTab).evaluate().isNotEmpty) 'Make',
          if (find.byType(SettingsTab).evaluate().isNotEmpty) 'Settings',
        ];
        expect(shown, [to], reason: 'from $from to $to');
        switch (to) {
          case 'Cards':
            await t.tapAt(const Offset(200, 220));
            await w.settle();
            expect(find.text('Try it'), findsOneWidget);
            await w.label('Back');
          case 'Make':
            await w.tap('Wi-Fi');
            expect(find.text('Write to a tag'), findsOneWidget);
            await w.label('Back');
          case 'Settings':
            final was = w.app.settings.look;
            await w.tap(was == 'light' ? 'Auto' : 'Light');
            expect(w.app.settings.look, isNot(was));
        }
      }
    }
    // Faster than the pages can follow.
    for (final tab in ['Cards', 'Make', 'Settings', 'Cards', 'Touch', 'Settings', 'Make']) {
      await t.tap(find.bySemanticsLabel(tab).hitTestable().last);
      await t.pump(const Duration(milliseconds: 40));
    }
    await w.settle();
    expect([TouchTab, WalletTab, MakeTab, SettingsTab].map((c) => find.byType(c).evaluate().length), [0, 0, 1, 0]);
  });
}
