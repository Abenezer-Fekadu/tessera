import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'model.dart';
import 'ndef.dart';
import 'phone.dart';

/// These put another app in front. They come last, and only one of them can be seen.
const opening = {'link', 'app', 'call', 'message', 'map', 'wifi', 'settings', 'contact', 'chat'};

const reasons = {
  'missing': 'Nothing on this phone can do that',
  'refused': 'Android does not allow it',
  'permission': 'Allow Tessera in the list, then touch again',
  'unsafe': 'That kind of address is not opened',
  'offline': 'The address could not be reached',
  'failed': 'It did not work',
};

/// Which of the two turns this touch is.
int nextTurn(SavedCard c) => c.turn == 1 ? 2 : 1;

List<Step> dueSteps(SavedCard c, int turn, DateTime now) {
  final due = [
    for (final s in c.job)
      if (s.due(turn, now)) s,
  ];
  return [
    for (final s in due)
      if (!opening.contains(s.type)) s,
    for (final s in due)
      if (opening.contains(s.type)) s,
  ];
}

class Runner {
  Runner(this.phone);
  final Phone phone;

  /// Null when it worked, or one of [reasons], or a sentence of its own.
  Future<String?> run(Step step, SavedCard card, DateTime now) async {
    switch (step.type) {
      case 'clock':
        final open = card.shifts.where((s) => s.end == null).lastOrNull;
        open == null ? card.shifts.add(Shift(now)) : open.end = now;
        return null;
      case 'count':
        card.counts.add(now);
        if (card.counts.length > 2000) card.counts.removeAt(0);
        return null;
      case 'show':
        return null; // The page that runs the job shows it.
      case 'say':
        return phone.act('say', {'text': fill('${step.with_['text'] ?? ''}', card, now)});
      case 'chat':
        final to = chatAddress('${step.with_['app']}', '${step.with_['to'] ?? ''}', '${step.with_['text'] ?? ''}');
        return to == null ? 'failed' : phone.act('link', {'url': to});
      case 'web':
        return web(step.with_);
      default:
        return phone.act(step.type, step.with_);
    }
  }

  /// Puts the time, the name of the card and today's count into a text.
  static String fill(String text, SavedCard card, DateTime now) => text
      .replaceAll('{time}', '${now.hour}:${'${now.minute}'.padLeft(2, '0')}')
      .replaceAll('{count}', '${card.countedOn(now)}')
      .replaceAll('{card}', card.name);

  static Future<String?> web(Map<String, dynamic> with_) async {
    final uri = Uri.tryParse('${with_['url'] ?? ''}'.trim());
    if (uri == null || uri.host.isEmpty || !const {'http', 'https'}.contains(uri.scheme)) return 'unsafe';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      return await () async {
        final body = '${with_['body'] ?? ''}';
        final post = with_['method'] == 'POST';
        final request = await client.openUrl(post ? 'POST' : 'GET', uri);
        if (post && body.isNotEmpty) {
          final json = body.trimLeft().startsWith(RegExp(r'[{\[]'));
          request.headers.contentType = ContentType(json ? 'application' : 'text', json ? 'json' : 'plain', charset: 'utf-8');
          request.add(utf8.encode(body));
        }
        final response = await request.close();
        return response.statusCode < 400 ? null : 'The address answered ${response.statusCode}';
      }().timeout(const Duration(seconds: 10));
    } catch (_) {
      return 'offline';
    } finally {
      client.close(force: true);
    }
  }
}
