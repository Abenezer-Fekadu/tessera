import 'bytes.dart';

class Money {
  const Money(this.amount, this.currency, [this.digits = 2]);
  final int amount;
  final String currency;
  final int digits;

  String get number {
    final whole = amount.abs() ~/ (digits == 2 ? 100 : 1);
    final grouped = '$whole'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
    return '${amount < 0 ? '−' : ''}$grouped${digits == 2 ? '.${(amount.abs() % 100).toString().padLeft(2, '0')}' : ''}';
  }

  @override
  String toString() => '$currency $number';
}

/// One line of a card's own log. The time is what a clock at the place showed.
class Trip {
  const Trip(this.title, this.time, {this.amount, this.left, this.timed = true});
  final String title;
  final DateTime? time;

  /// Negative when it was paid, positive when it was put on the card.
  final Money? amount;
  final Money? left;
  final bool timed;
}

class Purse {
  const Purse(this.name, this.place, {this.balance, this.trips = const [], this.serial, this.expires, this.facts = const []});
  final String name;
  final String place;
  final Money? balance;
  final List<Trip> trips;
  final String? serial;
  final DateTime? expires;
  final List<(String, String)> facts;
}

String _group(String s) => s.replaceAllMapped(RegExp(r'.{4}(?=.)'), (m) => '${m[0]} ');

/// The purse on a card, when it is one that lets anyone read it. [now] matters only for Octopus, whose zero moved.
Purse? readPurse(Map card, DateTime now) {
  Purse? safe(Purse? Function() read) {
    try {
      return read();
    } on RangeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  for (final app in (card['apps'] as List? ?? const []).cast<Map>()) {
    final aid = app['aid'] as String;
    final p = safe(
      () => aid == 'cepas'
          ? cepas(app)
          : aid.startsWith('d410')
          ? korea(app)
          : aid == 'a000000632010105'
          ? union(app)
          : null,
    );
    if (p != null) return p;
  }
  for (final system in (card['felica'] as List? ?? const []).cast<Map>()) {
    final p = safe(
      () => switch (system['code']) {
        0x0003 => japan(system),
        0x8008 => _octopus(system, '0117', 'Octopus', 'Hong Kong', 'HKD', now.isAfter(DateTime.utc(2017, 9, 30, 16)) ? 500 : 350),
        0x8005 => _octopus(system, '0118', 'Shenzhen Tong', 'Shenzhen', 'CNY', 350),
        _ => null,
      },
    );
    if (p != null) return p;
  }
  final files = (card['desfire'] as Map?)?['files'] as Map?;
  if (files != null) {
    return safe(
      () => files['314553/7'] != null
          ? opal(unhex(files['314553/7']))
          : files['9011f2/2'] != null
          ? clipper(files)
          : null,
    );
  }
  return null;
}

DateTime? _bcdDate(String h) {
  final (y, m, d) = (int.tryParse(h.substring(0, 4)), int.tryParse(h.substring(4, 6)), int.tryParse(h.substring(6, 8)));
  return y == null || m == null || d == null || y < 1990 || m < 1 || m > 12 || d < 1 || d > 31 ? null : DateTime(y, m, d);
}

DateTime? _bcdTime(String h) {
  final day = _bcdDate(h);
  final (hh, mm, ss) = (int.tryParse(h.substring(8, 10)), int.tryParse(h.substring(10, 12)), int.tryParse(h.substring(12, 14)));
  return day == null || hh == null || mm == null || ss == null ? null : DateTime(day.year, day.month, day.day, hh, mm, ss);
}

// Singapore: EZ-Link, NETS and the other CEPAS cards.

Purse cepas(Map app) {
  final p = unhex(app['purse']);
  Money money(int v) => Money(v, 'SGD');
  final can = hex(p.sublist(8, 16));
  final history = unhex(app['history'] ?? '');
  final trips = <Trip>[];
  for (var i = 0; i + 16 <= history.length; i += 16) {
    final r = history.sublist(i, i + 16);
    if (r.every((b) => b == 0)) continue;
    final note = String.fromCharCodes(r.sublist(8).where((c) => c >= 32 && c < 127)).trim();
    final what = switch (r[0]) {
      48 => 'MRT',
      49 => 'Bus',
      117 || 3 => 'Top-up',
      118 => 'Bus refund',
      0xf0 || 5 => 'Card issued',
      4 => 'Service',
      1 => 'Shop',
      _ => 'Other',
    };
    trips.add(Trip(note.isEmpty ? what : '$what · $note', DateTime(1995).add(Duration(seconds: be(r, 4, 4))), amount: money(signed(be(r, 1, 3), 24))));
  }
  return Purse(
    switch (can.substring(0, 3)) {
      '100' => 'EZ-Link',
      '111' => 'NETS FlashPay',
      _ => 'CEPAS card',
    },
    'Singapore',
    balance: money(signed(be(p, 2, 3), 24)),
    serial: _group(can),
    trips: trips,
    expires: DateTime(1995, 1, 1 + be(p, 24, 2)),
  );
}

// Korea and New Zealand: T-money, Cashbee, Snapper (KS X 6924).

Purse korea(Map app) {
  final fci = app['fci'] as String;
  final at = fci.indexOf('b02f');
  final info = at < 0 ? null : fci.substring(at + 4);
  final trips = <Trip>[];
  final log = (app['log'] as List? ?? const []).cast<String>();
  // Snapper is the same purse in Wellington. It gives itself away by leaving the end of every line empty.
  final snapper = log.isNotEmpty && log.every((r) => r.length == 92 && r.endsWith('f' * 40));
  Money money(int v) => snapper ? Money(v, 'NZD') : Money(v, 'KRW', 0);
  for (final r in log) {
    final b = unhex(r);
    if (b.length < 14) continue;
    final up = b[0] == 2;
    final amount = be(b, 10, 4);
    if (amount == 0) continue;
    trips.add(
      Trip(up ? 'Top-up' : 'Paid', b.length >= 33 ? _bcdTime(r.substring(52, 66)) : null, amount: money(up ? amount : -amount), left: money(be(b, 2, 4))),
    );
  }
  return Purse(
    snapper
        ? 'Snapper'
        : app['aid'] == 'd4100000140001'
        ? 'Cashbee'
        : 'T-money',
    snapper ? 'Wellington' : 'Korea',
    balance: app['balance'] == null ? null : money(be(unhex(app['balance']), 0, 4)),
    serial: info == null ? null : _group(info.substring(8, 24)),
    expires: info == null ? null : _bcdDate(info.substring(42, 50)),
    trips: trips,
  );
}

// China: T-Union.

Purse? union(Map app) {
  if (app['balance'] == null) return null;
  int purse(String? h) => h == null ? 0 : be(unhex(h), 0, 4) & 0x7fffffff;
  final (balance, owed) = (purse(app['balance']), purse(app['overdraft']));
  final info = app['info'] as String?;
  final trips = <Trip>[];
  for (final r in (app['log'] as List? ?? const []).cast<String>()) {
    final b = unhex(r);
    if (b.length < 23) continue;
    final (cost, up) = (be(b, 5, 4), b[9] == 2);
    if (cost == 0) continue;
    trips.add(Trip(up ? 'Top-up' : 'Paid', _bcdTime(r.substring(32, 46)), amount: Money(up ? cost : -cost, 'CNY')));
  }
  return Purse(
    'T-Union',
    'China',
    balance: Money(balance > 0 ? balance : -owed, 'CNY'),
    serial: info == null || info.length < 40 ? null : info.substring(21, 40),
    expires: info == null || info.length < 56 ? null : _bcdDate(info.substring(48, 56)),
    trips: trips,
  );
}

// Japan: Suica and the nine others that work like it.

const _japanese = {
  'Hayakaken': [0x2448, 0x2488, 0x24c8, 0x2508], 'ICOCA': [0x1a48, 0x1a88, 0x9608], 'Kitaca': [0x2088, 0x20c8, 0x2108, 0x2148], //
  'manaca': [0x9888, 0x98cc, 0x9908], 'nimoca': [0x1f48, 0x1fc8, 0x2008], 'PASMO': [0x1cc8, 0x1d08], 'PiTaPa': [0x1b88, 0x9748], //
  'SUGOCA': [0x21c8, 0x2208, 0x2248], 'Suica': [0x1808, 0x18c8], 'TOICA': [0x1e08, 0x1e48, 0x1e88],
};

String japaneseName(Iterable<int> services) {
  final found = [
    for (final MapEntry(:key, :value) in _japanese.entries)
      if (value.any(services.contains)) key,
  ];
  return found.length == 1 ? found.single : 'Japanese IC card';
}

Purse? japan(Map system) {
  final blocks = [for (final h in (system['blocks'] as Map?)?['090f'] as List? ?? const []) unhex(h as String)];
  if (blocks.isEmpty) return null;
  final trips = <Trip>[];
  for (final (i, b) in blocks.indexed) {
    if (be(b, 4, 2) == 0) continue;
    final shop = b[0] == 0xc7 || b[0] == 0xc8;
    final left = le(b, 10, 2);
    final before = i + 1 < blocks.length && be(blocks[i + 1], 4, 2) != 0 ? le(blocks[i + 1], 10, 2) : null;
    final (y, m, d) = (2000 + bits(b, 32, 7), bits(b, 39, 4), bits(b, 43, 5));
    final what = shop
        ? (b[0] == 0xc8 ? 'Vending machine' : 'Shop')
        : switch (b[1]) {
            0x01 => 'Train',
            0x02 => 'Charge',
            0x03 => 'Ticket',
            0x04 || 0x06 || 0x08 => 'Fare adjustment',
            0x05 => 'Admission',
            0x07 => 'Card issued',
            0x0d || 0x0f || 0x1f || 0x23 => 'Bus',
            0x11 => 'Card reissued',
            0x13 => 'Shinkansen',
            0x14 || 0x15 => 'Auto-charge',
            0x46 || 0xc6 => 'Shop',
            _ => b[0] == 0x05 ? 'Bus' : 'Other',
          };
    trips.add(
      Trip(
        what,
        shop ? DateTime(y, m, d, bits(b, 48, 5), bits(b, 53, 6)) : DateTime(y, m, d),
        amount: before == null ? null : Money(left - before, 'JPY', 0),
        left: Money(left, 'JPY', 0),
        timed: shop,
      ),
    );
  }
  return Purse(
    japaneseName((system['services'] as List? ?? const []).cast<int>()),
    'Japan',
    balance: Money(le(blocks.first, 10, 2), 'JPY', 0),
    trips: trips,
    expires: trips.isEmpty ? null : DateTime(trips.first.time!.year + 10, trips.first.time!.month, trips.first.time!.day),
  );
}

Purse? _octopus(Map system, String service, String name, String place, String currency, int zero) {
  final block = ((system['blocks'] as Map?)?[service] as List?)?.firstOrNull as String?;
  return block == null ? null : Purse(name, place, balance: Money((be(unhex(block), 0, 4) - zero) * 10, currency));
}

// Sydney: Opal. One small file, last byte first.

Purse opal(List<int> file) {
  final b = file.sublist(0, 16).reversed.toList();
  final time = DateTime(1980, 1, 1 + bits(b, 39, 15), 0, bits(b, 28, 11));
  final mode = switch (bits(b, 25, 3)) {
    0 => 'Train',
    1 => 'Ferry or light rail',
    2 => 'Bus',
    _ => 'Trip',
  };
  final what = switch (bits(b, 21, 4)) {
    1 || 4 => 'new journey',
    2 || 3 || 5 || 6 => 'transfer',
    7 || 8 => 'journey completed',
    9 || 10 => 'no tap off',
    11 => 'tap on reversed',
    12 => 'tap on refused',
    _ => '',
  };
  final serial = 3085220000000000 + bits(b, 96, 32) * 10 + bits(b, 92, 4);
  return Purse(
    'Opal',
    'Sydney',
    balance: Money(signed(bits(b, 54, 21), 21), 'AUD'),
    serial: _group('$serial'),
    trips: [Trip(what.isEmpty ? mode : '$mode, $what', time)],
    facts: [('Trips this week', '${bits(b, 16, 4)}'), ('Auto top-up', bits(b, 20, 1) == 1 ? 'On' : 'Off')],
  );
}

// San Francisco: Clipper.

const _agencies = {
  1: 'AC Transit',
  4: 'BART',
  6: 'Caltrain',
  8: 'County Connection',
  11: 'Golden Gate Transit',
  12: 'SMART',
  15: 'SamTrans',
  17: 'VTA',
  18: 'Muni',
  25: 'Golden Gate Ferry',
  27: 'SF Bay Ferry',
};

Purse clipper(Map files) {
  DateTime time(int s) => DateTime.utc(1900).add(Duration(seconds: s)).toLocal();
  final trips = <Trip>[];
  final log = unhex(files['9011f2/14'] ?? '');
  for (var i = 0; i + 32 <= log.length; i += 32) {
    final r = log.sublist(i, i + 32);
    if (be(r, 2, 2) == 0) continue;
    trips.add(Trip(_agencies[be(r, 2, 2)] ?? 'Trip', time(be(r, 12, 4)), amount: Money(-be(r, 6, 2), 'USD')));
  }
  final ups = unhex(files['9011f2/4'] ?? '');
  for (var i = 0; i + 32 <= ups.length; i += 32) {
    if (be(ups, i + 4, 4) != 0) trips.add(Trip('Top-up', time(be(ups, i + 4, 4)), amount: Money(be(ups, i + 14, 2), 'USD')));
  }
  trips.sort((a, b) => b.time!.compareTo(a.time!));
  final id = files['9011f2/8'] as String?;
  return Purse(
    'Clipper',
    'San Francisco',
    balance: Money(signed(be(unhex(files['9011f2/2']), 18, 2), 16), 'USD'),
    serial: id == null ? null : '${be(unhex(id), 1, 4)}',
    trips: trips,
  );
}
