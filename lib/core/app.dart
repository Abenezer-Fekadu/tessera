import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'card.dart';
import 'model.dart';
import 'phone.dart';
import 'runner.dart';
import 'store.dart';
import 'updates.dart';

/// Everything the app knows, and the only place that changes it.
class AppModel extends ChangeNotifier {
  AppModel(this.phone, {DateTime Function()? clock}) : now = clock ?? DateTime.now {
    updates.addListener(notifyListeners);
    phone.onInstalled = updates.ended;
  }

  final Phone phone;
  final DateTime Function() now;
  late final runner = Runner(phone);
  late final updates = Updates(phone);
  late Store _store = Store(null);
  Settings settings = Settings();
  List<SavedCard> cards = [];
  List<Touch> history = [];

  /// Loads what was stored. The cards that wait are let in after [shown].
  Future<void> open({Future<void> Function()? shown}) => phone.start(() async {
    _store = Store(phone.dir);
    final j = await _store.load();
    if (j != null) _take(j);
    await tellPhone();
    phone.states.listen((_) => notifyListeners());
    await shown?.call();
    unawaited(dailyUpdate());
  });

  Future<void> lookForUpdate() async {
    if (!await updates.look()) return;
    settings.looked = now();
    changed();
  }

  /// Once a day, and only as far as the settings allow.
  Future<void> dailyUpdate() async {
    final last = settings.looked;
    if (!settings.seek || phone.version.isEmpty || last != null && now().difference(last).inHours.abs() < 20 && updates.state == UpdateState.current) return;
    if (last == null || now().difference(last).inHours.abs() >= 20) await lookForUpdate();
    if (settings.autoUpdate && updates.state == UpdateState.found && await phone.call<bool>('wifi') == true) await updates.load();
  }

  /// The app went behind another one, so nobody is disturbed by a new version.
  void left() {
    if (settings.autoUpdate && updates.state == UpdateState.ready) updates.install(quietly: true);
  }

  void _take(Map<String, dynamic> j) {
    // Read everything before keeping anything: a file with a fault in the middle changes nothing.
    final s = Settings.fromJson(j['settings'] as Map<String, dynamic>? ?? {});
    final c = [for (final x in j['cards'] as List? ?? const []) SavedCard.fromJson(x as Map<String, dynamic>)];
    final h = [for (final x in j['history'] as List? ?? const []) Touch.fromJson(x as List)];
    settings = s;
    cards = c;
    history = h;
  }

  Map<String, dynamic> toJson() => {
    'tessera': 1,
    'settings': settings.toJson(),
    'cards': [for (final c in cards) c.toJson()],
    'history': [for (final h in history) h.toJson()],
  };

  void changed() {
    notifyListeners();
    _store.save(toJson());
  }

  Future<void> tellPhone() async => phone.call('options', {'deep': settings.deep, 'sound': settings.sound, 'background': settings.background});

  void setting(void Function(Settings s) change) {
    change(settings);
    if (!settings.history) history = [];
    changed();
    tellPhone();
  }

  SavedCard? saved(String key) => cards.where((c) => c.key == key).firstOrNull;

  /// The cards in the order of the wallet: pinned ones first, then the newest.
  List<SavedCard> get wallet => [...cards]..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.added.compareTo(a.added));

  /// Notes that a card was here, and gives the saved one, if there is one.
  SavedCard? touched(CardRead read) {
    final card = saved(read.key);
    if (card != null) {
      card.read = read;
      card.touches++;
      note(card, read);
    }
    if (settings.history) {
      final balance = read.purse?.balance;
      history.insert(0, Touch(read.time, read.key, card?.name ?? read.title, balance == null ? read.subtitle : '$balance'));
      if (history.length > 500) history.removeRange(500, history.length);
    }
    changed();
    return card;
  }

  void note(SavedCard card, CardRead read) {
    final balance = read.purse?.balance?.amount;
    if (balance == null || card.balances.lastOrNull?.$2 == balance) return;
    card.balances.add((read.time, balance));
    if (card.balances.length > 200) card.balances.removeAt(0);
  }

  SavedCard keep(CardRead read, String name) {
    final there = saved(read.key);
    if (there != null) return there;
    final card = SavedCard(key: read.key, name: name, read: read, added: now(), touches: 1, expires: read.purse?.expires);
    note(card, read);
    cards.add(card);
    changed();
    return card;
  }

  void forget(SavedCard card) {
    cards.remove(card);
    changed();
  }

  void putBack(SavedCard card) {
    if (saved(card.key) == null) cards.add(card);
    changed();
  }

  String backup() => const JsonEncoder.withIndent(' ').convert(toJson());

  /// Adds what a backup has to what is here. A card that is in both is taken from the backup. Null when it is not one.
  int? restore(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['tessera'] is! int) return null;
      final new_ = [for (final x in j['cards'] as List) SavedCard.fromJson(x as Map<String, dynamic>)];
      final before = [for (final x in j['history'] as List? ?? const []) Touch.fromJson(x as List)];
      final all = Settings.fromJson(j['settings'] as Map<String, dynamic>? ?? {});
      final keys = {for (final c in new_) c.key};
      cards = [
        for (final c in cards)
          if (!keys.contains(c.key)) c,
        ...new_,
      ];
      settings = all;
      final seen = <String>{};
      history = settings.history
          ? ([
              ...history,
              ...before,
            ]..sort((a, b) => b.time.compareTo(a.time))).where((h) => seen.add('${h.time.millisecondsSinceEpoch} ${h.key}')).take(500).toList()
          : [];
      changed();
      tellPhone();
      return new_.length;
    } catch (_) {
      return null;
    }
  }

  static String shiftsCsv(SavedCard c) {
    String two(int n) => '$n'.padLeft(2, '0');
    String at(DateTime? t) => t == null ? '' : '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
    return [
      'start,end,hours',
      for (final s in c.shifts) '${at(s.start)},${at(s.end)},${s.end == null ? '' : (s.end!.difference(s.start).inMinutes / 60).toStringAsFixed(2)}',
    ].join('\r\n');
  }
}
