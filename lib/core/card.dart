import 'bytes.dart';
import 'ndef.dart';
import 'purse.dart';

/// What sort of thing a card is, in the words of someone who holds it.
enum Kind { tag, transit, bank, access, chip }

/// yes: it takes messages. room: it is someone else's card, with memory left that anyone may use. locked: it had a
/// message and was locked. never: only whoever issued it can change it.
enum Change { yes, room, locked, never }

/// One reading of a card. Only the raw answers are kept, so a later version can understand an old reading better.
class CardRead {
  CardRead(this.raw, this.time) {
    _name();
  }

  factory CardRead.fromJson(Map<String, dynamic> j) => CardRead(j['raw'] as Map, DateTime.fromMillisecondsSinceEpoch(j['time'] as int));
  Map<String, dynamic> toJson() => {'raw': raw, 'time': time.millisecondsSinceEpoch};

  final Map raw;
  final DateTime time;

  late final String chip;
  late final Kind kind;
  late final String maker;
  int? _size;

  String get id => raw['id'] as String;
  List<String> get techs => (raw['techs'] as List).cast<String>();
  bool get cut => raw['cut'] == true;
  Map? get ndef => raw['ndef'] as Map?;
  Map? get bank => raw['bank'] as Map?;
  bool get writable => ndef?['writable'] == true || raw['formatable'] == true;
  bool get locked => ndef != null && ndef!['writable'] != true;
  Map? get _desfire => raw['desfire'] as Map?;

  /// Whether something of one's own can be put on it, going by what the card itself says.
  Change get change {
    if (writable) return Change.yes;
    if (ndef != null) return Change.locked;
    if ((_desfire?['room'] as int? ?? 0) >= 256) return Change.room;
    return Change.never;
  }

  int? get room => ndef?['max'] as int?;

  late final List<int> message = switch (ndef?['raw']) {
    final String h => unhex(h),
    final List l => l.cast<int>(),
    _ => const [],
  };
  late final List<Record> records = [
    for (final r in parseNdef(message))
      if (r.tnf != 0) r,
  ];
  late final List<Item> items = [for (final r in records) describe(r)];
  late final Purse? purse = readPurse(raw, time);

  /// Some chips make up a new serial number at every touch, so that nobody can follow the card by it.
  bool get _changing => techs.contains('NfcA') && id.length == 8 && id.startsWith('08') || techs.contains('NfcB');

  /// What the card is known by next time.
  late final String key = !_changing
      ? 'id:$id'
      : switch ((purse?.serial, bank?['print'])) {
          (final String s, _) => 'serial:${s.replaceAll(' ', '')}',
          (_, final String p) => 'print:$p',
          _ => 'model:${raw['sak'] ?? 'b'}:${raw['hist'] ?? raw['hiLayer'] ?? ''}:${bank?['aid'] ?? ''}',
        };

  /// Whether [key] tells this card from others of the same make.
  bool get unique => !key.startsWith('model:');

  String get title =>
      purse?.name ??
      switch (kind) {
        Kind.bank => bankName,
        Kind.tag => items.isEmpty ? (writable ? 'Blank tag' : 'Tag') : items.first.title,
        Kind.access => 'Access card',
        Kind.transit => 'Transit card',
        Kind.chip => 'Smart card',
      };

  String get bankName {
    final label = (bank?['label'] as String?) ?? '';
    final aid = (bank?['aid'] as String?) ?? '';
    const known = {
      'a000000003': 'Visa',
      'a000000004': 'Mastercard',
      'a000000025': 'American Express',
      'a000000065': 'JCB',
      'a000000152': 'Discover',
      'a000000333': 'UnionPay',
      'a000000042': 'CB',
    };
    final scheme = aid.length < 10 ? null : known[aid.substring(0, 10)];
    return label.isNotEmpty ? label.split(' ').map((w) => w.length < 4 ? w : w[0] + w.substring(1).toLowerCase()).join(' ') : scheme ?? 'Bank card';
  }

  String get subtitle => switch (kind) {
    Kind.transit => purse?.place ?? chip,
    Kind.bank => 'Bank card',
    _ => chip,
  };

  void _name() {
    final sak = raw['sak'] as int?;
    final desfire = (raw['desfire'] as Map?)?['version'] as String?;
    final version = raw['version'] as String?;
    final classic = raw['classic'] as Map?;
    var known = 'Contactless chip';
    if (desfire != null && desfire.length >= 14) {
      final v = unhex(desfire);
      final generation = switch (v[3] & 0x0f) {
        _ when v[1] == 8 => ' Light',
        1 => ' EV1',
        2 => ' EV2',
        3 => ' EV3',
        _ => '',
      };
      known = 'MIFARE DESFire$generation';
      _size = 1 << (v[5] >> 1);
    } else if (raw['bank'] != null) {
      known = 'EMV bank chip';
    } else if (version != null && version.length == 16) {
      final v = unhex(version);
      final (String name, int? size) = switch ((v[2], v[6])) {
        (4, 0x0b) => ('NTAG210', 48),
        (4, 0x0e) => ('NTAG212', 128),
        (4, 0x0f) => ('NTAG213', 144),
        (4, 0x11) => ('NTAG215', 504),
        (4, 0x13) => ('NTAG216', 888),
        (3, 0x0b) => ('MIFARE Ultralight EV1', 48),
        (3, 0x0e) => ('MIFARE Ultralight EV1', 128),
        (4, _) => ('NTAG', null),
        _ => ('MIFARE Ultralight', null),
      };
      known = name;
      _size = size;
    } else if (classic != null || (techs.contains('NfcA') && const {0x08, 0x09, 0x18, 0x88, 0x28, 0x38}.contains(sak) && !techs.contains('IsoDep'))) {
      final size = classic?['size'] as int? ?? const {0x09: 320, 0x18: 4096, 0x38: 4096}[sak] ?? 1024;
      known = size == 320 ? 'MIFARE Mini' : 'MIFARE Classic ${size ~/ 1024}K';
      _size = size;
    } else if (techs.contains('NfcF')) {
      known = 'FeliCa';
    } else if (techs.contains('NfcV')) {
      final info = raw['vInfo'] as String?;
      known = id.length == 16 && id.substring(12, 14) == '04' ? 'ICODE (ISO 15693)' : 'ISO 15693 tag';
      if (info != null) {
        // Serial, then the fields that the second byte promises, in this order.
        final v = unhex(info);
        final at = 10 + (v[1] & 1) + (v[1] >> 1 & 1);
        if (v[1] & 4 != 0 && v.length > at + 1) _size = (v[at] + 1) * ((v[at + 1] & 0x1f) + 1);
      }
    } else if (raw['ultralight'] != null || sak == 0 && techs.contains('NfcA') && !techs.contains('IsoDep')) {
      known = 'MIFARE Ultralight';
    } else if (techs.contains('IsoDep')) {
      known = 'Smart card (ISO 14443-4)';
    }
    chip = known;
    kind = purse != null
        ? Kind.transit
        : raw['bank'] != null
        ? Kind.bank
        : items.isNotEmpty || version != null || known.contains('Ultralight') || (raw['formatable'] == true && classic == null)
        ? Kind.tag
        : ndef != null && classic == null && desfire == null
        ? Kind.tag
        : classic != null || desfire != null || techs.contains('NfcV') || known.startsWith('MIFARE')
        ? Kind.access
        : Kind.chip;
    maker = _maker();
  }

  String _maker() {
    const names = {
      '02': 'STMicroelectronics',
      '04': 'NXP',
      '05': 'Infineon',
      '07': 'Texas Instruments',
      '08': 'Fujitsu',
      '16': 'EM Microelectronic',
      '1d': 'Shanghai Fudan',
    };
    if (techs.contains('NfcF')) return 'Sony';
    if (techs.contains('NfcV') && id.length == 16) return names[id.substring(12, 14)] ?? '';
    if (techs.contains('NfcA') && id.length == 14) return names[id.substring(0, 2)] ?? '';
    return '';
  }

  /// Everything technical, in the order someone would ask.
  List<(String, String)> facts({bool hide = false}) {
    final classic = raw['classic'] as Map?;
    final radio = [
      if (techs.contains('NfcA')) 'ISO 14443-3A', if (techs.contains('NfcB')) 'ISO 14443-3B', //
      if (techs.contains('NfcF')) 'JIS 6319-4', if (techs.contains('NfcV')) 'ISO 15693', if (techs.contains('IsoDep')) 'ISO 14443-4',
    ];
    return [
      ('Chip', chip),
      if (maker.isNotEmpty) ('Made by', maker),
      ('Serial number', hide ? '•• •• •• ••' : pairs(id, ' ')),
      if (_changing) ('Serial changes', unique ? 'Yes. Known by its content instead' : 'Yes. Only its model can be recognised'),
      if (_size != null) ('Memory', _size! >= 1024 ? '${_size! ~/ 1024} KB' : '$_size bytes'),
      if (room != null) ('Used', '${message.length} of $room bytes'),
      if (ndef != null)
        ('Can be written', writable ? 'Yes' : 'No, it is locked')
      else if (raw['formatable'] == true)
        ('Can be written', 'Yes, after formatting'),
      if (classic?['open'] != null) ('Sectors on factory keys', '${classic!['open']} of ${classic['sectors']}'),
      if (raw['desfire'] case {'apps': final List apps}) ('Applications', apps.isEmpty ? 'None listed' : apps.map((a) => pairs(a as String, '')).join(', ')),
      if (_desfire?['room'] case final int n) ('Free for anyone', '$n bytes'),
      if (raw['felica'] case final List systems when systems.isNotEmpty)
        ('Systems', systems.map((s) => ((s as Map)['code'] as int).toRadixString(16).padLeft(4, '0').toUpperCase()).join(', ')),
      ('Radio', radio.join(', ')),
      if (raw['atqa'] != null) ('ATQA / SAK', '${pairs(raw['atqa'], ' ')} / ${(raw['sak'] as int).toRadixString(16).padLeft(2, '0').toUpperCase()}'),
      if (raw['hist'] case final String h when h.isNotEmpty) ('Historical bytes', pairs(h, ' ')),
      if (raw['pmm'] != null) ('PMm', pairs(raw['pmm'], ' ')),
      if (raw['ms'] != null) ('Read in', '${raw['ms']} ms'),
    ];
  }

  /// Memory as (address, bytes) rows, when it was read.
  List<(String, String)> get memory {
    final m = raw['memory'] as Map?;
    if (m == null) return const [];
    final (data, step) = (m['data'] as String, (m['size'] as int) * 2);
    return [
      for (var i = 0; i + step <= data.length; i += step)
        ((i ~/ step).toRadixString(16).padLeft(2, '0').toUpperCase(), pairs(data.substring(i, i + step), ' ')),
    ];
  }

  String report({bool hide = false}) => [
    title,
    subtitle,
    '',
    for (final (k, v) in facts(hide: hide)) '$k: $v',
    if (purse?.balance != null) 'Balance: ${purse!.balance}',
    for (final i in items) '${i.kind}: ${i.data['url'] ?? i.title}',
    if (memory.isNotEmpty) ...['', for (final (a, b) in memory) '$a  $b'],
  ].join('\n');
}
