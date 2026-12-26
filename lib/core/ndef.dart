import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';

/// One NDEF record as it stands on a tag.
class Record {
  const Record(this.tnf, this.type, this.payload, [this.id = const []]);
  final int tnf;
  final List<int> type;
  final List<int> id;
  final List<int> payload;

  String get typeName => latin1.decode(type);
}

/// Reads a message. A tag can hold anything, so a broken one gives what could be read before the break.
List<Record> parseNdef(List<int> b) {
  final out = <Record>[];
  var i = 0;
  List<int>? chunkType;
  var chunkTnf = 0;
  final chunk = BytesBuilder();
  try {
    while (i < b.length) {
      final head = b[i++];
      final typeLength = b[i++];
      final int length;
      if (head & 0x10 != 0) {
        length = b[i++];
      } else {
        length = be(b, i, 4);
        i += 4;
      }
      final idLength = head & 0x08 != 0 ? b[i++] : 0;
      final type = b.sublist(i, i += typeLength);
      final id = b.sublist(i, i += idLength);
      final payload = b.sublist(i, i += length);
      final tnf = head & 7;
      if (head & 0x20 != 0) {
        if (tnf != 6) (chunkType, chunkTnf) = (type, tnf);
        chunk.add(payload);
      } else if (tnf == 6) {
        chunk.add(payload);
        out.add(Record(chunkTnf, chunkType ?? const [], chunk.takeBytes()));
      } else {
        out.add(Record(tnf, type, payload, id));
      }
      if (head & 0x40 != 0) break;
    }
  } on RangeError {
    // Cut short.
  }
  return out;
}

Uint8List encodeNdef(List<Record> records) {
  final out = BytesBuilder();
  for (final (i, r) in records.indexed) {
    final short = r.payload.length < 256;
    out.addByte((i == 0 ? 0x80 : 0) | (i == records.length - 1 ? 0x40 : 0) | (short ? 0x10 : 0) | (r.id.isNotEmpty ? 8 : 0) | r.tnf);
    out.addByte(r.type.length);
    final n = r.payload.length;
    out.add(short ? [n] : [n >> 24 & 255, n >> 16 & 255, n >> 8 & 255, n & 255]);
    if (r.id.isNotEmpty) out.addByte(r.id.length);
    out
      ..add(r.type)
      ..add(r.id)
      ..add(r.payload);
  }
  return out.toBytes();
}

final emptyNdef = encodeNdef([const Record(0, [], [])]);

/// What a record is for a person. [kind] is one of: link, text, wifi, contact, call, mail, message, map, app, other.
class Item {
  const Item(this.kind, this.title, this.data);
  final String kind;
  final String title;
  final Map<String, String> data;
}

const _prefixes = [
  '', 'http://www.', 'https://www.', 'http://', 'https://', 'tel:', 'mailto:', 'ftp://anonymous:anonymous@', 'ftp://ftp.', 'ftps://', //
  'sftp://', 'smb://', 'nfs://', 'ftp://', 'dav://', 'news:', 'telnet://', 'imap:', 'rtsp://', 'urn:', 'pop:', 'sip:', 'sips:', 'tftp:', //
  'btspp://',
  'btl2cap://',
  'btgoep://',
  'tcpobex://',
  'irdaobex://',
  'file://',
  'urn:epc:id:',
  'urn:epc:tag:',
  'urn:epc:pat:',
  'urn:epc:raw:',
  'urn:epc:',
  'urn:nfc:',
];

Item describe(Record r) {
  try {
    if (r.tnf == 1 && r.typeName == 'U' && r.payload.isNotEmpty) {
      final head = r.payload[0] < _prefixes.length ? _prefixes[r.payload[0]] : '';
      return describeUri(head + utf8.decode(r.payload.sublist(1), allowMalformed: true));
    }
    if (r.tnf == 3) return describeUri(utf8.decode(r.type, allowMalformed: true));
    if (r.tnf == 1 && r.typeName == 'T' && r.payload.isNotEmpty) {
      final skip = 1 + (r.payload[0] & 0x3f);
      final body = r.payload.sublist(skip);
      return Item('text', r.payload[0] & 0x80 != 0 ? _utf16(body) : utf8.decode(body, allowMalformed: true), {});
    }
    if (r.tnf == 1 && r.typeName == 'Sp') {
      // A smart poster is a message inside the record. Its link is what matters; a title makes it nicer.
      final inner = parseNdef(r.payload).map(describe).toList();
      final link = inner.where((i) => i.data.containsKey('url')).firstOrNull;
      final title = inner.where((i) => i.kind == 'text').firstOrNull;
      if (link != null) return Item(link.kind, title?.title ?? link.title, link.data);
    }
    if (r.tnf == 4 && r.typeName == 'android.com:pkg') {
      final name = utf8.decode(r.payload, allowMalformed: true);
      return Item('app', name, {'package': name});
    }
    if (r.tnf == 2) {
      final type = r.typeName.toLowerCase();
      if (type == 'application/vnd.wfa.wsc') {
        final w = _wifi(r.payload);
        if (w != null) return Item('wifi', w['name']!, w);
      }
      if (type == 'text/vcard' || type == 'text/x-vcard') {
        final c = _contact(utf8.decode(r.payload, allowMalformed: true));
        return Item('contact', c['name']!.isEmpty ? 'Contact' : c['name']!, c);
      }
      if (type.startsWith('text/')) return Item('text', utf8.decode(r.payload, allowMalformed: true), {});
      return Item('other', type, {'size': '${r.payload.length}'});
    }
  } catch (_) {
    // Falls through: shown as something unknown rather than not at all.
  }
  return Item('other', r.type.isEmpty ? 'Unknown record' : r.typeName, {'size': '${r.payload.length}'});
}

Item describeUri(String uri) {
  final at = uri.indexOf(':');
  final scheme = at < 0 ? '' : uri.substring(0, at).toLowerCase();
  final rest = uri.substring(at + 1);
  String plain(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  Map<String, String> query() => Uri.tryParse(uri)?.queryParameters ?? const {};
  switch (scheme) {
    case 'tel':
      return Item('call', plain(rest), {'number': plain(rest), 'url': uri});
    case 'mailto':
      final to = plain(rest.split('?').first);
      return Item('mail', to, {'to': to, 'subject': query()['subject'] ?? '', 'url': uri});
    case 'sms' || 'smsto':
      final to = plain(rest.split('?').first);
      return Item('message', to, {'number': to, 'text': query()['body'] ?? '', 'url': uri});
    case 'geo':
      final q = query()['q'];
      return Item('map', q == null || q.isEmpty ? rest.split('?').first : q, {'place': q ?? rest.split('?').first, 'url': uri});
    case 'http' || 'https':
      final u = Uri.tryParse(uri);
      final host = (u?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
      return Item('link', host.isEmpty ? uri : host, {'url': uri});
  }
  return Item(scheme.isEmpty ? 'text' : 'link', uri, {'url': uri});
}

String _utf16(List<int> b) {
  var little = false;
  var i = 0;
  if (b.length >= 2 && (b[0] == 0xff && b[1] == 0xfe || b[0] == 0xfe && b[1] == 0xff)) {
    little = b[0] == 0xff;
    i = 2;
  }
  return String.fromCharCodes([for (; i + 1 < b.length; i += 2) little ? b[i + 1] << 8 | b[i] : b[i] << 8 | b[i + 1]]);
}

Map<String, String>? _wifi(List<int> b) {
  String? name;
  var password = '';
  var security = 'wpa2';
  void walk(List<int> b) {
    var i = 0;
    while (i + 4 <= b.length) {
      final (id, n) = (be(b, i, 2), be(b, i + 2, 2));
      if (i + 4 + n > b.length) return;
      final v = b.sublist(i + 4, i + 4 + n);
      switch (id) {
        case 0x100e:
          walk(v);
        case 0x1045:
          name = utf8.decode(v, allowMalformed: true);
        case 0x1027:
          password = utf8.decode(v, allowMalformed: true);
        case 0x1003 when n == 2:
          security = be(v, 0, 2) == 1 ? 'open' : 'wpa2';
      }
      i += 4 + n;
    }
  }

  walk(b);
  return name == null ? null : {'name': name!, 'password': password, 'security': security};
}

Map<String, String> _contact(String card) {
  final out = {'name': '', 'phone': '', 'email': '', 'company': '', 'site': ''};
  String clean(String s) => s.replaceAllMapped(RegExp(r'\\([,;\\nN])'), (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!);
  var structured = '';
  for (final line in card.replaceAll(RegExp(r'\r?\n[ \t]'), '').split(RegExp(r'\r?\n'))) {
    final at = line.indexOf(':');
    if (at < 0) continue;
    final key = line.substring(0, at).split(';').first.split('.').last.toUpperCase();
    final value = line.substring(at + 1);
    void put(String k, String v) => out[k] = out[k]!.isEmpty ? clean(v.trim()) : out[k]!;
    switch (key) {
      case 'FN':
        put('name', value);
      case 'N':
        final p = value.split(RegExp(r'(?<!\\);'));
        structured = [if (p.length > 1) p[1], p[0]].where((s) => s.isNotEmpty).join(' ');
      case 'TEL':
        put('phone', value.replaceFirst('tel:', ''));
      case 'EMAIL':
        put('email', value);
      case 'ORG':
        put('company', value.split(RegExp(r'(?<!\\);')).first);
      case 'URL':
        put('site', value);
    }
  }
  if (out['name']!.isEmpty) out['name'] = clean(structured);
  return out;
}

// Making records.

Record uriRecord(String uri) {
  var best = 0;
  for (var i = 1; i < _prefixes.length; i++) {
    if (uri.startsWith(_prefixes[i]) && _prefixes[i].length > _prefixes[best].length) best = i;
  }
  return Record(1, const [0x55], [best, ...utf8.encode(uri.substring(_prefixes[best].length))]);
}

Record textRecord(String text) => Record(1, const [0x54], [2, 0x65, 0x6e, ...utf8.encode(text)]);

Record appRecord(String package) => Record(4, latin1.encode('android.com:pkg'), utf8.encode(package));

Record wifiRecord(String name, String password) {
  final open = password.isEmpty;
  List<int> field(int id, List<int> v) => [id >> 8, id & 255, v.length >> 8, v.length & 255, ...v];
  final credential = [
    ...field(0x1026, [1]),
    ...field(0x1045, utf8.encode(name)),
    ...field(0x1003, open ? [0, 1] : [0, 0x20]),
    ...field(0x100f, open ? [0, 1] : [0, 8]),
    ...field(0x1027, utf8.encode(password)),
    ...field(0x1020, List.filled(6, 0xff)),
  ];
  return Record(2, latin1.encode('application/vnd.wfa.wsc'), field(0x100e, credential));
}

Record contactRecord({required String name, String phone = '', String email = '', String company = '', String site = ''}) {
  String safe(String s) => s.trim().replaceAll('\\', r'\\').replaceAll(';', r'\;').replaceAll(',', r'\,').replaceAll('\n', r'\n');
  final parts = name.trim().split(RegExp(r'\s+'));
  final last = parts.length > 1 ? parts.removeLast() : '';
  final card = [
    'BEGIN:VCARD', 'VERSION:3.0', //
    'N:${safe(last)};${safe(parts.join(' '))};;;', 'FN:${safe(name)}',
    if (phone.trim().isNotEmpty) 'TEL;TYPE=CELL:${phone.trim()}',
    if (email.trim().isNotEmpty) 'EMAIL:${email.trim()}',
    if (company.trim().isNotEmpty) 'ORG:${safe(company)}',
    if (site.trim().isNotEmpty) 'URL:${webAddress(site)}',
    'END:VCARD',
  ].join('\r\n');
  return Record(2, latin1.encode('text/vcard'), utf8.encode(card));
}

/// People write "example.org". A tag needs the whole address.
String webAddress(String s) {
  final t = s.trim();
  return t.isEmpty || RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:(?!\d)').hasMatch(t) ? t : 'https://$t';
}

/// A page that opens a conversation in Telegram or WhatsApp. Telegram takes a name or a number, WhatsApp only a number
/// with its country in front.
String? chatAddress(String app, String to, String text) {
  final t = to.trim().replaceFirst(RegExp(r'^(https?://)?(t\.me|wa\.me)/'), '');
  final digits = t.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^00'), '');
  final number = RegExp(r'^\+?[\d\s()./-]+$').hasMatch(t) && digits.length >= 8 && !t.startsWith(RegExp('0(?!0)'));
  final said = text.trim().isEmpty ? '' : '?text=${Uri.encodeComponent(text.trim())}';
  if (app == 'whatsapp') return number ? 'https://wa.me/$digits$said' : null;
  if (number) return 'https://t.me/+$digits$said';
  final name = t.replaceFirst('@', '');
  return RegExp(r'^[a-zA-Z]\w{3,31}$').hasMatch(name) ? 'https://t.me/$name$said' : null;
}

/// The record for what was filled in under Make. Null while something that is needed is missing.
Record? recordFor(String kind, Map<String, String> f) {
  String v(String k) => (f[k] ?? '').trim();
  String q(String s) => Uri.encodeComponent(s);
  return switch (kind) {
    'link' => v('url').isEmpty ? null : uriRecord(webAddress(v('url'))),
    'text' => v('text').isEmpty ? null : textRecord(f['text']!),
    'wifi' => v('name').isEmpty || (v('password').isNotEmpty && v('password').length < 8) ? null : wifiRecord(v('name'), v('password')),
    'contact' => v('name').isEmpty ? null : contactRecord(name: v('name'), phone: v('phone'), email: v('email'), company: v('company'), site: v('site')),
    'call' => v('number').isEmpty ? null : uriRecord('tel:${v('number').replaceAll(RegExp(r'[^\d+*#]'), '')}'),
    'mail' => !v('to').contains('@') ? null : uriRecord('mailto:${v('to')}${v('subject').isEmpty ? '' : '?subject=${q(v('subject'))}'}'),
    'message' =>
      v('number').isEmpty ? null : uriRecord('sms:${v('number').replaceAll(RegExp(r'[^\d+*#]'), '')}${v('text').isEmpty ? '' : '?body=${q(v('text'))}'}'),
    'map' => v('place').isEmpty ? null : uriRecord('geo:0,0?q=${q(v('place'))}'),
    'chat' => switch (chatAddress(v('app'), v('to'), v('text'))) {
      final String a => uriRecord(a),
      _ => null,
    },
    'app' => v('package').isEmpty ? null : appRecord(v('package')),
    _ => null,
  };
}
