import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'phone.dart';

/// A version that was published, with what it brings.
class Release {
  const Release({required this.version, required this.notes, this.date, this.url = '', this.size = 0, this.sha = ''});
  final String version;
  final List<String> notes;
  final DateTime? date;
  final String url;
  final int size;

  /// What GitHub worked out from the file. The phone works it out again before it installs.
  final String sha;
}

enum UpdateState { idle, looking, current, found, loading, ready, installing, failed }

/// Whether [a] comes after [b]. Numbers are compared as numbers: 1.10.0 is newer than 1.9.0.
bool newer(String a, String b) {
  List<int> parts(String s) => [for (final p in s.split(RegExp(r'[+-]')).first.split('.')) int.tryParse(p) ?? 0];
  final (x, y) = (parts(a), parts(b));
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}

/// The lines of a list, without the marks around them.
List<String> noteLines(String text) => [
  for (final l in text.split(RegExp(r'\r?\n')))
    if (l.trim().startsWith(RegExp(r'[-*] '))) l.trim().substring(2).replaceAll(RegExp(r'\*\*|`'), '').trim(),
];

/// What CHANGELOG.md says about each version, the newest first.
List<Release> readChanges(String text) => [
  for (final part in text.split(RegExp(r'^## ', multiLine: true)).skip(1)) Release(version: part.split('\n').first.trim(), notes: noteLines(part)),
];

/// Looks for new versions on GitHub, fetches them, and hands them to Android.
class Updates extends ChangeNotifier {
  Updates(this.phone, {this.api = 'https://api.github.com'});
  static const repo = 'Abenezer-Fekadu/tessera';
  static const page = 'https://github.com/$repo/releases';

  final Phone phone;
  final String api;
  UpdateState state = UpdateState.idle;

  /// Why it failed: private, busy, offline, broken, permission, full, or the words of Android.
  String why = '';
  Release? next;
  double progress = 0;
  bool _stop = false;

  bool get working => const {UpdateState.looking, UpdateState.loading, UpdateState.installing}.contains(state);

  void _be(UpdateState s, [String reason = '']) {
    state = s;
    why = reason;
    notifyListeners();
  }

  HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 12)
    ..userAgent = 'Tessera';

  /// True when GitHub answered, whatever it said.
  Future<bool> look() async {
    if (working) return false;
    _be(UpdateState.looking);
    final client = _client();
    try {
      final request = await client.getUrl(Uri.parse('$api/repos/$repo/releases/latest'));
      request.headers.set('Accept', 'application/vnd.github+json');
      final response = await request.close().timeout(const Duration(seconds: 20));
      final text = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        _be(UpdateState.failed, switch (response.statusCode) {
          404 => 'private',
          403 || 429 => 'busy',
          _ => 'broken',
        });
        return false;
      }
      final found = _read(jsonDecode(text) as Map<String, dynamic>);
      if (found == null || !newer(found.version, phone.version)) {
        next = null;
        _be(UpdateState.current);
        return true;
      }
      next = found;
      final file = _file(found);
      _be(file != null && file.existsSync() && file.lengthSync() == found.size ? UpdateState.ready : UpdateState.found);
      return true;
    } on FormatException {
      _be(UpdateState.failed, 'broken');
    } on TypeError {
      _be(UpdateState.failed, 'broken');
    } catch (_) {
      _be(UpdateState.failed, 'offline');
    } finally {
      client.close(force: true);
    }
    return false;
  }

  static Release? _read(Map<String, dynamic> j) {
    final apk = (j['assets'] as List).cast<Map<String, dynamic>>().where((a) => '${a['name']}'.endsWith('.apk')).firstOrNull;
    if (apk == null) return null;
    final digest = '${apk['digest'] ?? ''}';
    return Release(
      version: '${j['tag_name']}'.replaceFirst('v', ''),
      notes: noteLines('${j['body'] ?? ''}'),
      date: DateTime.tryParse('${j['published_at']}')?.toLocal(),
      url: apk['browser_download_url'] as String,
      size: apk['size'] as int,
      sha: digest.startsWith('sha256:') ? digest.substring(7) : '',
    );
  }

  File? _file(Release r) => phone.cache == null ? null : File('${phone.cache}/updates/${r.version.replaceAll(RegExp(r'[^\w.]'), '')}.apk');

  void stop() => _stop = true;

  Future<void> load() async {
    final r = next;
    final file = r == null ? null : _file(r);
    if (r == null || file == null || working) return;
    _stop = false;
    progress = 0;
    _be(UpdateState.loading);
    final part = File('${file.path}.part');
    final client = _client();
    IOSink? out;
    try {
      // Older downloads are of no use any more.
      if (await file.parent.exists()) await file.parent.delete(recursive: true);
      await file.parent.create(recursive: true);
      final response = await (await client.getUrl(Uri.parse(r.url))).close();
      if (response.statusCode != 200) return _be(UpdateState.failed, response.statusCode == 404 ? 'private' : 'broken');
      out = part.openWrite();
      var got = 0;
      await for (final bytes in response.timeout(const Duration(seconds: 30))) {
        if (_stop) break;
        out.add(bytes);
        got += bytes.length;
        final p = r.size == 0 ? 0.0 : (got / r.size).clamp(0.0, 1.0);
        if (p - progress >= .01) {
          progress = p;
          await out.flush();
          notifyListeners();
        }
      }
      await out.close();
      out = null;
      if (_stop) {
        await part.delete();
        return _be(UpdateState.found);
      }
      if (got != r.size) return _be(UpdateState.failed, 'offline');
      await part.rename(file.path);
      _be(UpdateState.ready);
    } on FileSystemException {
      _be(UpdateState.failed, 'full');
    } catch (_) {
      _be(UpdateState.failed, 'offline');
    } finally {
      try {
        await out?.close();
      } catch (_) {}
      client.close(force: true);
    }
  }

  /// [quietly] only goes on when Android will not ask anything, for when nobody is looking.
  Future<void> install({bool quietly = false}) async {
    final r = next;
    final file = r == null ? null : _file(r);
    if (r == null || file == null || working) return;
    if (!quietly) _be(UpdateState.installing);
    final wrong = await phone.call<String>('install', {'path': file.path, 'sha': r.sha, 'quietly': quietly});
    if (wrong == null || quietly) return;
    if (wrong == 'broken') await file.delete().catchError((_) => file);
    // It is still there after the permission was given, so the button stays.
    wrong == 'permission' ? _be(UpdateState.ready, wrong) : _be(UpdateState.failed, wrong);
  }

  /// What Android said in the end. When it worked there is nobody left to hear it.
  void ended(String how) {
    if (state == UpdateState.installing) how.isEmpty ? _be(UpdateState.ready) : _be(UpdateState.failed, how);
  }
}
