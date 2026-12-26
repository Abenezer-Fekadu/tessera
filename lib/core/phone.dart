import 'dart:async';

import 'package:flutter/services.dart';

import 'bytes.dart';

class PhoneApp {
  const PhoneApp(this.package, this.name, this.icon);
  final String package;
  final String name;
  final Uint8List? icon;
}

/// The Dart end of the bridge. In a test, or anywhere without the Android side, every call answers "nothing".
class Phone {
  static const _channel = MethodChannel('tessera');

  final _cards = StreamController<(Map, bool)>.broadcast(sync: true);
  final _written = StreamController<Map>.broadcast(sync: true);
  final _touched = StreamController<void>.broadcast(sync: true);
  final _shared = StreamController<void>.broadcast(sync: true);
  final _state = StreamController<String>.broadcast(sync: true);

  /// What a card said, and whether it was touched outside the app.
  Stream<(Map, bool)> get cards => _cards.stream;
  Stream<Map> get written => _written.stream;

  /// A card is there and is being read. The answer follows.
  Stream<void> get touched => _touched.stream;
  Stream<void> get shared => _shared.stream;
  Stream<String> get states => _state.stream;

  String state = 'none';
  bool canShare = false;
  String? dir;
  String version = '';
  int sdk = 0;
  String? cache;
  int build = 0;
  DateTime? installed, updated;

  /// How an install ended, when it did not work.
  void Function(String how)? onInstalled;

  Future<T?> call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Tells Android where the files are kept, then lets the cards in that waited for the app to open.
  Future<void> start(Future<void> Function() load) async {
    final waiting = <MethodCall>[];
    var loaded = false;
    _channel.setMethodCallHandler((c) async => loaded ? handle(c) : waiting.add(c));
    final me = await call<Map>('ready');
    if (me != null) {
      dir = me['dir'] as String;
      state = me['state'] as String;
      canShare = me['share'] == true;
      version = me['version'] as String? ?? '';
      sdk = me['sdk'] as int;
      cache = me['cache'] as String?;
      build = me['build'] as int? ?? 0;
      DateTime? time(Object? ms) => ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
      installed = time(me['installed']);
      updated = time(me['updated']);
    }
    await load();
    loaded = true;
    waiting.forEach(handle);
  }

  void handle(MethodCall c) {
    switch (c.method) {
      case 'state':
        state = c.arguments as String;
        _state.add(state);
      case 'touch':
        _touched.add(null);
      case 'card':
        final m = Map.of(c.arguments as Map);
        final outside = m.remove('outside') == true;
        _cards.add((storable(m) as Map, outside));
      case 'written':
        _written.add(c.arguments as Map);
      case 'installed':
        onInstalled?.call(c.arguments as String);
      case 'shared':
        _shared.add(null);
    }
  }

  Future<String?> act(String type, Map<String, dynamic> with_) async => call<String>('act', {'type': type, 'with': with_});

  Future<List<PhoneApp>> apps() async => [
    for (final a in (await call<List>('apps') ?? const []).cast<Map>()) PhoneApp(a['package'] as String, a['name'] as String, a['icon'] as Uint8List?),
  ];
}

/// The same thing in what JSON can hold: bytes become hex, keys become text.
Object? storable(Object? v) => switch (v) {
  final Uint8List b => hex(b),
  final Map m => <String, dynamic>{for (final e in m.entries) '${e.key}': storable(e.value)},
  final List l => [for (final x in l) storable(x)],
  _ => v,
};
