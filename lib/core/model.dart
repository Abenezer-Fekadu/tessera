import 'card.dart';

/// A step of a job: what to do, with what, on which touch and at what time of day.
class Step {
  Step(this.type, [Map<String, dynamic>? with_, this.turn = 0, this.from, this.to]) : with_ = with_ ?? {};
  factory Step.fromJson(Map<String, dynamic> j) =>
      Step(j['type'] as String, Map.of(j['with'] as Map<String, dynamic>? ?? {}), j['turn'] as int? ?? 0, j['from'] as int?, j['to'] as int?);

  final String type;
  final Map<String, dynamic> with_;

  /// 0 at every touch, 1 when it goes on, 2 when it goes off again.
  int turn;

  /// Minutes after midnight. Both or neither.
  int? from;
  int? to;

  Step copy() => Step(type, Map.of(with_), turn, from, to);
  Map<String, dynamic> toJson() => {'type': type, 'with': with_, if (turn != 0) 'turn': turn, if (from != null) 'from': from, if (to != null) 'to': to};

  bool due(int turnNow, DateTime now) {
    if (turn != 0 && turn != turnNow) return false;
    if (from == null || to == null || from == to) return true;
    final m = now.hour * 60 + now.minute;
    return from! < to! ? m >= from! && m < to! : m >= from! || m < to!;
  }
}

/// From when to when. Open while [end] is null.
class Shift {
  Shift(this.start, [this.end]);
  factory Shift.fromJson(List j) => Shift(_time(j[0]), j.length > 1 && j[1] != null ? _time(j[1]) : null);
  final DateTime start;
  DateTime? end;
  List toJson() => [start.millisecondsSinceEpoch, end?.millisecondsSinceEpoch];
  Duration length(DateTime now) => (end ?? now).difference(start);
}

DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);

class SavedCard {
  SavedCard({
    required this.key,
    required this.name,
    required this.read,
    required this.added,
    this.palette,
    this.shuffle = 0,
    this.note = '',
    this.pinned = false,
    this.touches = 0,
    this.expires,
    List<Step>? job,
    this.leave = true,
    this.turn = 0,
    List<Shift>? shifts,
    List<(DateTime, int)>? balances,
    List<DateTime>? counts,
    this.bank,
    this.bankCode = '',
    this.bankApp,
  }) : job = job ?? [],
       shifts = shifts ?? [],
       balances = balances ?? [],
       counts = counts ?? [];

  factory SavedCard.fromJson(Map<String, dynamic> j) => SavedCard(
    key: j['key'] as String,
    name: j['name'] as String,
    read: CardRead.fromJson(j['read'] as Map<String, dynamic>),
    added: _time(j['added']), //
    palette: j['palette'] as int?,
    shuffle: j['shuffle'] as int? ?? 0,
    note: j['note'] as String? ?? '',
    pinned: j['pinned'] == true,
    touches: j['touches'] as int? ?? 0,
    expires: j['expires'] == null ? null : _time(j['expires']),
    job: [for (final s in j['job'] as List? ?? const []) Step.fromJson(s as Map<String, dynamic>)],
    leave: j['leave'] != false,
    turn: j['turn'] as int? ?? 0,
    shifts: [for (final s in j['shifts'] as List? ?? const []) Shift.fromJson(s as List)],
    balances: [for (final b in j['balances'] as List? ?? const []) (_time((b as List)[0]), b[1] as int)],
    bank: j['bank'] as String?,
    bankCode: j['bankCode'] as String? ?? '',
    bankApp: j['bankApp'] as Map<String, dynamic>?,
    counts: [for (final c in j['counts'] as List? ?? const []) _time(c)],
  );

  final String key;
  String name;
  CardRead read;
  final DateTime added;

  /// Null for the colours that come from the serial number.
  int? palette;
  int shuffle;
  String note;
  bool pinned;
  int touches;
  DateTime? expires;
  List<Step> job;

  /// Go back to where the phone was when the job is done.
  bool leave;

  /// Which turn was the last one: 0 before the first touch, then 1 and 2 in turns.
  int turn;
  List<Shift> shifts;
  List<(DateTime, int)> balances;

  /// Each time that it was counted.
  List<DateTime> counts;

  /// Which bank it is from, the code of its menu, and its app as package and name.
  String? bank;
  String bankCode;
  Map<String, dynamic>? bankApp;

  bool get alternates => job.any((s) => s.turn != 0);

  Map<String, dynamic> toJson() => {
    'key': key, 'name': name, 'read': read.toJson(), 'added': added.millisecondsSinceEpoch, 'palette': palette, 'shuffle': shuffle, 'note': note, //
    'pinned': pinned, 'touches': touches, 'expires': expires?.millisecondsSinceEpoch, 'job': [for (final s in job) s.toJson()], 'leave': leave, 'turn': turn,
    'shifts': [for (final s in shifts) s.toJson()],
    if (bank != null) 'bank': bank, if (bankCode.isNotEmpty) 'bankCode': bankCode, if (bankApp != null) 'bankApp': bankApp,
    'counts': [for (final c in counts) c.millisecondsSinceEpoch],
    'balances': [
      for (final (t, b) in balances) [t.millisecondsSinceEpoch, b],
    ],
  };

  int countedOn(DateTime day) => counts.where((c) => c.year == day.year && c.month == day.month && c.day == day.day).length;

  Duration worked(DateTime from, DateTime to, DateTime now) {
    var sum = Duration.zero;
    for (final s in shifts) {
      final a = s.start.isBefore(from) ? from : s.start;
      final e = s.end ?? now;
      final b = e.isAfter(to) ? to : e;
      if (b.isAfter(a)) sum += b.difference(a);
    }
    return sum;
  }
}

/// A line of the history.
class Touch {
  Touch(this.time, this.key, this.title, this.what);
  factory Touch.fromJson(List j) => Touch(_time(j[0]), j[1] as String, j[2] as String, j[3] as String);
  final DateTime time;
  final String key;
  final String title;
  final String what;
  List toJson() => [time.millisecondsSinceEpoch, key, title, what];
}

class Settings {
  Settings();
  factory Settings.fromJson(Map<String, dynamic> j) => Settings()
    ..look = j['look'] as String? ?? 'system'
    ..accent = j['accent'] as int? ?? 0
    ..motion = j['motion'] != false
    ..haptics = j['haptics'] != false
    ..sound = j['sound'] == true
    ..background = j['background'] != false
    ..deep = j['deep'] == true
    ..openLinks = j['openLinks'] == true
    ..askFirst = j['askFirst'] == true
    ..history = j['history'] != false
    ..hide = j['hide'] == true
    ..seek = j['seek'] != false
    ..autoUpdate = j['autoUpdate'] != false
    ..looked = j['looked'] == null ? null : _time(j['looked']);

  /// system, light, dark or black.
  String look = 'system';
  int accent = 0;
  bool motion = true;
  bool haptics = true;
  bool sound = false;
  bool background = true;
  bool deep = false;
  bool openLinks = false;
  bool askFirst = false;
  bool history = true;
  bool hide = false;

  /// Looks for a new version once a day.
  bool seek = true;
  bool autoUpdate = true;
  DateTime? looked;

  Map<String, dynamic> toJson() => {
    'look': look,
    'accent': accent,
    'motion': motion,
    'haptics': haptics,
    'sound': sound,
    'background': background,
    'deep': deep,
    'openLinks': openLinks,
    'askFirst': askFirst,
    'history': history,
    'hide': hide,
    'seek': seek,
    'autoUpdate': autoUpdate,
    'looked': looked?.millisecondsSinceEpoch,
  };
}
