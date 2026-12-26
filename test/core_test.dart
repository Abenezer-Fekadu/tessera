import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/core/app.dart';
import 'package:tessera/core/banks.dart';
import 'package:tessera/core/bytes.dart';
import 'package:tessera/core/card.dart';
import 'package:tessera/core/model.dart';
import 'package:tessera/core/ndef.dart';
import 'package:tessera/core/phone.dart';
import 'package:tessera/core/purse.dart';
import 'package:tessera/core/runner.dart';
import 'package:tessera/core/store.dart';
import 'package:tessera/core/updates.dart';

import 'samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('messages', () {
    Item trip(String kind, Map<String, String> f) => describe(parseNdef(encodeNdef([recordFor(kind, f)!])).single);

    test('everything that can be written reads back as what was meant', () {
      expect(trip('link', {'url': 'www.sbb.ch/en?a=1'}).data['url'], 'https://www.sbb.ch/en?a=1');
      expect(trip('link', {'url': 'localhost:8123/x'}).data['url'], 'https://localhost:8123/x');
      expect(trip('text', {'text': 'Grüezi 👋'}).title, 'Grüezi 👋');
      expect(trip('wifi', {'name': 'Café', 'password': 'pass word'}).data, {'name': 'Café', 'password': 'pass word', 'security': 'wpa2'});
      expect(trip('wifi', {'name': 'Guest'}).data['security'], 'open');
      expect(trip('call', {'number': '+41 44 123 45 67'}).data['number'], '+41441234567');
      expect(trip('mail', {'to': 'a@b.ch', 'subject': 'Hello & bye'}).data['subject'], 'Hello & bye');
      expect(trip('message', {'number': '079 1', 'text': 'On my way, 5 min'}).data['text'], 'On my way, 5 min');
      expect(trip('map', {'place': 'Zürich HB, Gleis 7'}).title, 'Zürich HB, Gleis 7');
      expect(trip('app', {'package': 'org.x'}).data['package'], 'org.x');
      final c = trip('contact', {'name': 'Ada Maria Keller', 'phone': '+41', 'email': 'a@b.ch', 'company': 'Uhren; Söhne, AG', 'site': 'b.ch'});
      expect(c.data, {'name': 'Ada Maria Keller', 'phone': '+41', 'email': 'a@b.ch', 'company': 'Uhren; Söhne, AG', 'site': 'https://b.ch'});
    });

    test('chats, by name and by number', () {
      expect(chatAddress('telegram', '@some_name', ''), 'https://t.me/some_name');
      expect(chatAddress('telegram', 't.me/some_name', 'Hi & bye'), 'https://t.me/some_name?text=Hi%20%26%20bye');
      expect(chatAddress('telegram', '+251 91 123 4567', ''), 'https://t.me/+251911234567');
      expect(chatAddress('whatsapp', '00251-91-123-4567', 'Selam'), 'https://wa.me/251911234567?text=Selam');
      // Without its country a number would open a stranger's chat.
      expect(chatAddress('whatsapp', '0911234567', ''), isNull);
      expect(chatAddress('telegram', '0911234567', ''), isNull);
      expect(chatAddress('whatsapp', 'some_name', ''), isNull);
      expect(trip('chat', {'app': 'telegram', 'to': 'some_name'}).data['url'], 'https://t.me/some_name');
    });

    test('what is not complete is not written', () {
      expect(recordFor('wifi', {'name': 'x', 'password': 'short'}), isNull);
      expect(recordFor('mail', {'to': 'nobody'}), isNull);
      expect(recordFor('link', {'url': ' '}), isNull);
    });

    test('long records, chunks and broken tags', () {
      final long = 'x' * 1000;
      expect(describe(parseNdef(encodeNdef([textRecord(long)])).single).title, long);
      // "Hello" in two chunks.
      expect(describe(parseNdef([0xb1, 1, 5, 0x54, 2, 0x65, 0x6e, 0x48, 0x65, 0x56, 0, 3, 0x6c, 0x6c, 0x6f]).single).title, 'Hello');
      final whole = encodeNdef([uriRecord('https://example.org'), textRecord('second')]);
      for (var n = 0; n < whole.length; n++) {
        parseNdef(whole.sublist(0, n)).map(describe).toList();
      }
      expect(parseNdef(whole.sublist(0, whole.length - 2)), hasLength(1));
    });

    test('a smart poster gives its link under its title', () {
      final inside = encodeNdef([textRecord('Timetable'), uriRecord('https://sbb.ch')]);
      final i = describe(Record(1, 'Sp'.codeUnits, inside));
      expect((i.title, i.data['url']), ('Timetable', 'https://sbb.ch'));
    });
  });

  // Dumps with a known meaning, from the tests of Metrodroid.
  group('purses', () {
    test('T-money', () {
      final p = korea(tmoney['apps'].first as Map);
      expect('${p.balance}', 'KRW 17,650');
      expect(p.serial, '1010 0300 0012 3456');
      expect(p.expires, DateTime(2021, 7, 26));
      expect('${p.trips.first.amount}', 'KRW −13,500');
      expect(p.trips.first.time, DateTime(2016, 12, 11, 11, 26, 27));
      expect(p.trips.map((t) => t.title), contains('Top-up'));
    });
    test('Opal', () {
      final p = opal(unhex('87d61200e004002a0014cc44a4133930'));
      expect(p.serial, '3085 2200 1234 5670');
      expect('${p.balance}', 'AUD 3.36');
      expect(p.trips.single.time, DateTime(2015, 10, 5, 9, 6));
      expect(p.trips.single.title, 'Bus, journey completed');
      expect(opal(unhex('85D25E07230520A70044DA380419FFFF')).trips.single.time, DateTime(2018, 3, 31, 9));
    });
    test('Octopus, before and after its zero moved', () {
      Purse at(String block, DateTime t) => readPurse({
        'felica': [
          {
            'code': 0x8008,
            'blocks': {
              '0117': [block],
            },
          },
        ],
      }, t)!;
      expect('${at('00000164000000000000000000000021', DateTime.utc(2017, 10, 2)).balance}', 'HKD −14.40');
      expect('${at('000001520000000000000000000086B1', DateTime.utc(2016)).balance}', 'HKD −1.20');
    });
    test('Clipper', () {
      final p = clipper({
        '9011f2/2': '0000000000000000000000000000000000007777',
        '9011f2/8': '0022229533',
        '9011f2/4': '000002cfde440000781234560000138800000000000000000000000000000000',
        '9011f2/14': '000000040000027600000000de580000de58100000080027000000000000006f',
      });
      expect((p.serial, '${p.balance}'), ('572691763', 'USD 305.83'));
      expect(p.trips.map((t) => t.time!.millisecondsSinceEpoch), [1521320320000, 1520009600000]);
      expect(p.trips.map((t) => '${t.amount}'), ['USD −6.30', 'USD 50.00']);
      expect(p.trips.first.title, 'BART');
    });
    test('the Japanese cards tell themselves apart by their services', () {
      expect(japaneseName([0x48, 0x090f, 0x1808, 0x180a, 0x1848, 0x18c8, 0x2308]), 'Suica');
      expect(japaneseName([0x1848, 0x1908, 0x1cc8, 0x1d0a, 0x2308]), 'PASMO');
      expect(japaneseName([0x1a48, 0x9608]), 'ICOCA');
      expect(japaneseName([0x8b, 0x90f, 0x108f]), 'Japanese IC card');
    });
    test('Suica', () {
      final p = CardRead(suica, DateTime(2026)).purse!;
      expect((p.name, '${p.balance}'), ('Suica', 'JPY 1,820'));
      expect(p.trips.map((t) => t.title), ['Train', 'Vending machine', 'Charge']);
      expect(p.trips.map((t) => '${t.amount}'), ['JPY −180', 'JPY −130', 'null']);
      expect(p.trips[1].time, DateTime(2026, 11, 3, 8, 41));
    });
    test('CEPAS', () {
      final p = cepas({
        'purse': '0201000381${'00' * 3}1009123456789012${'00' * 8}2d1e2000${'00' * 34}',
        'history': '30ffff880000000142462d434741202000000000000000000000000000000000',
      });
      expect((p.name, '${p.balance}', p.serial), ('EZ-Link', 'SGD 8.97', '1009 1234 5678 9012'));
      expect((p.trips.single.title, '${p.trips.single.amount}'), ('MRT · BF-CGA', 'SGD −1.20'));
    });
    test('nonsense never throws', () {
      expect(
        readPurse({
          'apps': [
            {'aid': 'cepas', 'purse': '00'},
            {'aid': 'd4100000030001', 'fci': 'b02f', 'balance': '00'},
          ],
        }, DateTime(2026)),
        isNull,
      );
      expect(
        readPurse({
          'desfire': {
            'files': {'314553/7': '00'},
          },
        }, DateTime(2026)),
        isNull,
      );
    });
  });

  group('cards', () {
    CardRead read(Map m) => CardRead(m, DateTime(2026, 12, 26));

    test('are named for what they are', () {
      expect((read(ntag).chip, read(ntag).kind, read(ntag).title), ('NTAG215', Kind.tag, 'sbb.ch'));
      expect((read(swiss).chip, read(swiss).kind), ('MIFARE DESFire EV2', Kind.access));
      expect((read(closedBank).title, read(closedBank).kind), ('Debit Mastercard', Kind.bank));
      expect((read(skiPass).chip, read(skiPass).maker, read(skiPass).kind), ('ICODE (ISO 15693)', 'NXP', Kind.access));
      expect(read(tmoney).title, 'T-money');
      expect(
        read({
          'id': '04aabbcc',
          'techs': ['NfcA'],
          'sak': 0x18,
        }).chip,
        'MIFARE Classic 4K',
      );
      expect(read({'id': '01', 'techs': <String>[]}).kind, Kind.chip);
    });

    test('a card whose serial changes is known by its content', () {
      final again = read({...closedBank, 'id': '08ffffff'});
      expect(again.key, read(closedBank).key);
      expect(again.unique, isTrue);
      final silent = read({
        'id': '08010203',
        'techs': ['NfcA', 'IsoDep'],
        'sak': 0x20,
        'hist': '8073',
      });
      expect(silent.unique, isFalse);
    });

    test('nothing in a stored reading of a bank card looks like a card number', () {
      expect(RegExp(r'\d{14,19}').hasMatch(read(closedBank).toJson()['raw'].toString()), isFalse);
    });

    test('say whether anything can be put on them', () {
      Change of(Map m) => CardRead(m, DateTime(2026)).change;
      expect(of(ntag), Change.yes);
      expect(
        of({
          ...ntag,
          'ndef': {...ntag['ndef'] as Map, 'writable': false},
        }),
        Change.locked,
      );
      expect(of(swiss), Change.never);
      expect(of(openCard), Change.room);
      expect(of(closedBank), Change.never);
    });

    test('survive being stored', () {
      final back = CardRead.fromJson(read(ntag).toJson());
      expect((back.title, back.items.first.data['url'], back.memory.length), ('sbb.ch', 'https://sbb.ch', read(ntag).memory.length));
    });
  });

  group('jobs', () {
    test('a time window may pass midnight', () {
      final night = Step('torch', {}, 0, 22 * 60, 6 * 60);
      expect(
        [
          for (final h in [21, 22, 23, 0, 5, 6]) night.due(1, DateTime(2026, 1, 1, h)),
        ],
        [false, true, true, true, true, false],
      );
      final day = Step('torch', {}, 0, 8 * 60, 17 * 60);
      expect(
        [
          for (final h in [7, 8, 16, 17]) day.due(1, DateTime(2026, 1, 1, h)),
        ],
        [false, true, true, false],
      );
    });

    test('take turns, and what opens another app comes last', () {
      final c = SavedCard(
        key: 'k',
        name: 'n',
        read: CardRead(swiss, DateTime(2026)),
        added: DateTime(2026),
        job: [Step('link'), Step('torch', {}, 1), Step('quiet', {}, 2), Step('copy')],
      );
      expect(dueSteps(c, nextTurn(c), DateTime(2026)).map((s) => s.type), ['torch', 'copy', 'link']);
      c.turn = 1;
      expect(dueSteps(c, nextTurn(c), DateTime(2026)).map((s) => s.type), ['quiet', 'copy', 'link']);
    });

    test('the clock opens and closes, and hours are cut at the edges of the day', () async {
      final c = SavedCard(key: 'k', name: 'n', read: CardRead(swiss, DateTime(2026)), added: DateTime(2026));
      final r = Runner(Phone());
      await r.run(Step('clock'), c, DateTime(2026, 1, 1, 22));
      expect(c.worked(DateTime(2026, 1, 1), DateTime(2026, 1, 2), DateTime(2026, 1, 1, 23)), const Duration(hours: 1));
      await r.run(Step('clock'), c, DateTime(2026, 1, 2, 2));
      expect(c.worked(DateTime(2026, 1, 2), DateTime(2026, 1, 3), DateTime(2026, 1, 5)), const Duration(hours: 2));
      expect(AppModel.shiftsCsv(c), 'start,end,hours\r\n2026-01-01 22:00,2026-01-02 02:00,4.00');
    });

    test('counts, and says how many', () async {
      final c = SavedCard(key: 'k', name: 'Pills', read: CardRead(swiss, DateTime(2026)), added: DateTime(2026));
      final runner = Runner(Phone());
      await runner.run(Step('count'), c, DateTime(2026, 12, 25, 23, 59));
      await runner.run(Step('count'), c, DateTime(2026, 12, 26, 8));
      await runner.run(Step('count'), c, DateTime(2026, 12, 26, 9, 5));
      expect(Runner.fill('{card}: {count} at {time}', c, DateTime(2026, 12, 26, 9, 5)), 'Pills: 2 at 9:05');
      expect(SavedCard.fromJson(c.toJson()).counts, c.counts);
      expect(SavedCard.fromJson(c.toJson()..remove('counts')).counts, isEmpty);
    });

    test('a web address is really called', () async {
      await HttpOverrides.runZoned(() async {
        final server = await HttpServer.bind('127.0.0.1', 0);
        final got = <String>[];
        server.listen((r) async {
          got.add('${r.method} ${r.uri.path} ${r.headers.contentType?.mimeType} ${await r.map(String.fromCharCodes).join()}');
          r.response.statusCode = r.uri.path == '/no' ? 500 : 200;
          await r.response.close();
        });
        final base = 'http://127.0.0.1:${server.port}';
        expect(await Runner.web({'url': '$base/light', 'method': 'POST', 'body': '{"on":1}'}), isNull);
        expect(await Runner.web({'url': '$base/no'}), contains('500'));
        expect(got.first, 'POST /light application/json {"on":1}');
        await server.close(force: true);
        expect(await Runner.web({'url': '$base/gone'}), 'offline');
      }, createHttpClient: (c) => _Real().createHttpClient(c));
      expect(await Runner.web({'url': 'file:///etc/passwd'}), 'unsafe');
    });
  });

  group('storage', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('tessera'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('a damaged file falls back to the one before', () async {
      final s = Store(dir.path);
      await s.save({'n': 1});
      await s.save({'n': 2});
      File('${dir.path}/tessera.json').writeAsStringSync('{"n":');
      expect(await Store(dir.path).load(), {'n': 1});
    });

    test('a backup brings everything back, and something else is refused whole', () {
      final a = AppModel(Phone(), clock: () => DateTime(2026, 12, 26));
      final card = a.keep(a_(swiss), 'Old SwissPass')
        ..job = [
          Step('timer', {'seconds': 300}, 1, 60, 120),
        ]
        ..note = 'Expired';
      a.touched(card.read);
      final b = AppModel(Phone());
      expect(b.restore(a.backup()), 1);
      final c = b.cards.single;
      expect((c.name, c.note, c.job.single.with_['seconds'], c.job.single.from, c.touches), ('Old SwissPass', 'Expired', 300, 60, 2));
      expect(b.restore(a.backup()), 1);
      expect((b.cards.length, b.history.length), (1, 1));
      expect(b.restore('{"cards":[]}'), isNull);
      expect(b.restore('hello'), isNull);
      expect(b.restore('{"tessera":1,"cards":[{"key":"x"}]}'), isNull);
      expect(b.cards.single.name, 'Old SwissPass');
    });

    test('switching the history off empties it', () {
      final a = AppModel(Phone())..touched(a_(ntag));
      expect(a.history, hasLength(1));
      a.setting((s) => s.history = false);
      a.touched(a_(ntag));
      expect(a.history, isEmpty);
    });
  });

  group('updates', () {
    late HttpServer server;
    late Directory dir;
    var status = 200, cut = false;
    final file = List.generate(200000, (i) => i % 251);
    var tag = 'v1.10.0';
    setUp(() async {
      status = 200;
      cut = false;
      tag = 'v1.10.0';
      dir = await Directory.systemTemp.createTemp('tessera');
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((r) async {
        r.response.statusCode = status;
        if (r.uri.path == '/app') {
          r.response.add(cut ? file.sublist(0, 9000) : file);
        } else {
          expect(r.uri.path, '/repos/${Updates.repo}/releases/latest');
          r.response.write(
            '{"tag_name":"$tag","body":"Hi\\n\\n- **One** thing\\n- Two","published_at":"2026-12-26T10:00:00Z","assets":[{"name":"notes.txt"},'
            '{"name":"tessera.apk","size":${file.length},"digest":"sha256:ab12","browser_download_url":"http://127.0.0.1:${server.port}/app"}]}',
          );
        }
        await r.response.close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });
    Updates make() => Updates(
      Phone()
        ..version = '1.9.3'
        ..cache = dir.path,
      api: 'http://127.0.0.1:${server.port}',
    );

    test('are found, fetched whole, and still there the next time', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final u = make();
        expect(await u.look(), isTrue);
        expect((u.state, u.next!.version, u.next!.sha), (UpdateState.found, '1.10.0', 'ab12'));
        expect(u.next!.notes, ['One thing', 'Two']);
        await u.load();
        expect(u.state, UpdateState.ready);
        expect(File('${dir.path}/updates/1.10.0.apk').readAsBytesSync(), file);
        final later = make();
        await later.look();
        expect(later.state, UpdateState.ready);
      }, _Real());
    });

    test('say what went wrong', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final u = make();
        tag = 'v1.9.3';
        await u.look();
        expect(u.state, UpdateState.current);
        tag = 'v1.10.0';
        await u.look();
        cut = true;
        await u.load();
        expect((u.state, u.why), (UpdateState.failed, 'offline'));
        expect(File('${dir.path}/updates/1.10.0.apk').existsSync(), isFalse);
        status = 404;
        expect(await u.look(), isFalse);
        expect(u.why, 'private');
        status = 403;
        await u.look();
        expect(u.why, 'busy');
      }, _Real());
    });

    test('compare as versions, and the changes are read', () {
      expect(newer('1.10.0', '1.9.9'), isTrue);
      expect(newer('1.1.0', '1.1.0'), isFalse);
      expect(newer('1.0.9', '1.1.0'), isFalse);
      final all = readChanges(File('CHANGELOG.md').readAsStringSync());
      final version = RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
      expect(all.first.version, version, reason: 'The newest version has its notes');
      expect(all.every((r) => r.notes.isNotEmpty), isTrue);
    });

    test('the banks are told apart, and their codes can be dialled', () {
      expect({for (final b in banks) b.id}.length, banks.length);
      for (final b in banks) {
        expect(b.code.isEmpty || isCode(b.code), isTrue, reason: b.name);
      }
      expect(['*901*1#', '8980', '+251911234567'].every(isCode), isTrue);
      expect(['*901', 'hello', '#', '*#06#'].any(isCode), isFalse);
    });
  });

  test('cards that wait for the app to load are not lost', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('tessera');
    messenger.setMockMethodCallHandler(channel, (c) async {
      if (c.method != 'ready') return null;
      messenger.handlePlatformMessage('tessera', const StandardMethodCodec().encodeMethodCall(MethodCall('card', {...swiss, 'outside': true})), (_) {});
      return {'dir': Directory.systemTemp.path, 'state': 'on', 'share': true, 'version': '1', 'sdk': 36};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final phone = Phone();
    final got = <bool>[];
    phone.cards.listen((c) => got.add(c.$2));
    await phone.start(() => Future.delayed(const Duration(milliseconds: 20)));
    expect(got, [true]);
  });
}

CardRead a_(Map m) => CardRead(m, DateTime(2026, 12, 26));

class _Real extends HttpOverrides {}
