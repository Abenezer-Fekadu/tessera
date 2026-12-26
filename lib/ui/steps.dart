import 'package:material_ui/material_ui.dart' hide Step;

import '../core/model.dart';
import '../core/ndef.dart';
import 'parts.dart';

/// A thing to fill in. [options] makes it a choice, otherwise it is text.
class Field {
  const Field(this.key, this.label, {this.hint, this.keyboard = TextInputType.text, this.needed = false, this.lines = 1, this.options});
  final String key, label;
  final String? hint;
  final TextInputType keyboard;
  final bool needed;
  final int lines;
  final List<(String, String)>? options;
}

class StepKind {
  const StepKind(this.type, this.name, this.icon, this.say, {this.fields = const [], this.start = const {}, this.about = ''});
  final String type, name, about;
  final IconData icon;
  final String Function(Map<String, dynamic> w) say;
  final List<Field> fields;
  final Map<String, dynamic> start;

  bool ready(Map<String, dynamic> w) => switch (type) {
    'app' => '${w['package'] ?? ''}'.isNotEmpty,
    'chat' => chatAddress('${w['app']}', '${w['to'] ?? ''}', '') != null,
    _ => fields.every((f) => !f.needed || '${w[f.key] ?? ''}'.trim().isNotEmpty),
  };
}

const _onOff = [('toggle', 'Switch over'), ('on', 'On'), ('off', 'Off')];
String _to(Map w, String on, String off, String toggle) => switch (w['to']) {
  'on' => on,
  'off' => off,
  _ => toggle,
};

const chatApps = [('telegram', 'Telegram'), ('whatsapp', 'WhatsApp')];

final stepKinds = <StepKind>[
  StepKind(
    'clock',
    'Track time',
    Icons.timelapse_rounded,
    (_) => 'Start or stop the clock',
    about: 'The first touch starts it, the next one stops it. The hours add up on the card.',
  ),
  StepKind(
    'count',
    'Count',
    Icons.exposure_plus_1_rounded,
    (_) => 'Count one more',
    about: 'Medicine, water, training, visits. The card keeps when each one was.',
  ),
  StepKind(
    'show',
    'Show a note',
    Icons.sticky_note_2_rounded,
    (w) => 'Show “${w['text']}”',
    about: 'Large on the screen until you close it. A member number, an account number, a list for the way out.',
    fields: const [Field('text', 'Note', needed: true, lines: 3)],
  ),
  StepKind(
    'say',
    'Say something',
    Icons.record_voice_over_rounded,
    (w) => 'Say “${w['text']}”',
    about: 'Read aloud. {time}, {count} and {card} become the time, how often it was counted today, and the name of the card.',
    fields: const [Field('text', 'Text', hint: 'It is {time}. Take your keys.', needed: true, lines: 2)],
  ),
  StepKind(
    'chat',
    'Open a chat',
    Icons.forum_rounded,
    (w) => 'Chat with ${w['to']}',
    start: const {'app': 'telegram'},
    about: 'Opens the conversation, with the message ready. You send it. A number needs its country in front, such as +251.',
    fields: const [
      Field('app', 'App', options: chatApps),
      Field('to', 'Name or number', hint: '+251 91 123 4567', needed: true),
      Field('text', 'Message', lines: 2),
    ],
  ),
  StepKind('app', 'Open an app', Icons.apps_rounded, (w) => 'Open ${w['name'] ?? 'an app'}'),
  StepKind(
    'link',
    'Open a page',
    Icons.public_rounded,
    (w) => 'Open ${'${w['url'] ?? ''}'.replaceFirst(RegExp(r'^https?://(www\.)?'), '')}',
    fields: const [Field('url', 'Address', hint: 'example.org', keyboard: TextInputType.url, needed: true)],
  ),
  StepKind(
    'torch',
    'Torch',
    Icons.flashlight_on_rounded,
    (w) => _to(w, 'Torch on', 'Torch off', 'Torch on or off'),
    start: const {'to': 'toggle'},
    fields: const [Field('to', 'Torch', options: _onOff)],
  ),
  StepKind(
    'quiet',
    'Do Not Disturb',
    Icons.do_not_disturb_on_rounded,
    (w) => _to(w, 'Do Not Disturb on', 'Do Not Disturb off', 'Do Not Disturb on or off'),
    start: const {'to': 'toggle'},
    about: 'Android asks once whether Tessera may do this.',
    fields: const [Field('to', 'Do Not Disturb', options: _onOff)],
  ),
  StepKind(
    'ringer',
    'Ringer',
    Icons.vibration_rounded,
    (w) => switch (w['to']) {
      'silent' => 'Ringer silent',
      'vibrate' => 'Ringer on vibrate',
      _ => 'Ringer on',
    },
    start: const {'to': 'vibrate'},
    fields: const [
      Field('to', 'Ringer', options: [('normal', 'Ring'), ('vibrate', 'Vibrate'), ('silent', 'Silent')]),
    ],
  ),
  StepKind('volume', 'Media volume', Icons.volume_up_rounded, (w) => 'Media volume ${w['percent']}%', start: const {'percent': 40}),
  StepKind(
    'media',
    'Music',
    Icons.play_circle_rounded,
    (w) => switch (w['to']) {
      'play' => 'Play music',
      'pause' => 'Pause music',
      'next' => 'Next track',
      _ => 'Play or pause music',
    },
    start: const {'to': 'toggle'},
    about: 'Works with the app that played last.',
    fields: const [
      Field('to', 'Music', options: [('toggle', 'Play or pause'), ('play', 'Play'), ('pause', 'Pause'), ('next', 'Next')]),
    ],
  ),
  StepKind(
    'timer',
    'Timer',
    Icons.hourglass_bottom_rounded,
    (w) => 'Timer for ${span(Duration(seconds: w['seconds'] as int? ?? 0))}',
    start: const {'seconds': 600, 'label': ''},
    fields: const [Field('label', 'Name', hint: 'Tea')],
  ),
  StepKind(
    'alarm',
    'Alarm',
    Icons.alarm_rounded,
    (w) => 'Alarm at ${minutes((w['hour'] as int? ?? 7) * 60 + (w['minute'] as int? ?? 0))}',
    start: const {'hour': 7, 'minute': 0, 'label': ''},
    fields: const [Field('label', 'Name', hint: 'Wake up')],
  ),
  StepKind(
    'call',
    'Call',
    Icons.call_rounded,
    (w) => 'Dial ${w['number']}',
    about: 'Puts the number in the dialler. You start the call. Codes such as *889# work too.',
    fields: const [Field('number', 'Number', keyboard: TextInputType.phone, needed: true)],
  ),
  StepKind(
    'message',
    'Text message',
    Icons.sms_rounded,
    (w) => 'Message to ${w['number']}',
    about: 'Writes the message. You send it.',
    fields: const [
      Field('number', 'Number', keyboard: TextInputType.phone, needed: true),
      Field('text', 'Message', hint: 'On my way home', lines: 3),
    ],
  ),
  StepKind(
    'map',
    'Show a place',
    Icons.near_me_rounded,
    (w) => 'Show ${w['place']} on the map',
    fields: const [Field('place', 'Place or address', hint: 'Zürich HB', needed: true)],
  ),
  StepKind(
    'wifi',
    'Join a Wi-Fi',
    Icons.wifi_rounded,
    (w) => 'Join ${w['name']}',
    about: 'Android asks before it saves the network.',
    fields: const [
      Field('name', 'Network', needed: true),
      Field('password', 'Password', hint: 'Empty for an open network'),
    ],
  ),
  StepKind(
    'web',
    'Call a web address',
    Icons.webhook_rounded,
    (w) => 'Call ${Uri.tryParse('${w['url']}')?.host ?? 'a web address'}',
    start: const {'method': 'GET'},
    about: 'For smart homes and automations, such as a Home Assistant webhook. Nothing opens on the screen.',
    fields: const [
      Field('url', 'Address', hint: 'http://…', keyboard: TextInputType.url, needed: true),
      Field('method', 'Method', options: [('GET', 'GET'), ('POST', 'POST')]),
      Field('body', 'Body, for POST', lines: 3),
    ],
  ),
  StepKind(
    'copy',
    'Copy a text',
    Icons.content_copy_rounded,
    (w) => 'Copy “${w['text']}”',
    about: 'A member number, an IBAN, an address you often paste.',
    fields: const [Field('text', 'Text', needed: true, lines: 2)],
  ),
  StepKind(
    'settings',
    'Phone settings',
    Icons.tune_rounded,
    (w) =>
        'Open ${switch (w['page']) {
          'wifi' => 'the internet panel',
          'bluetooth' => 'Bluetooth settings',
          'display' => 'display settings',
          'battery' => 'battery use',
          'nfc' => 'NFC settings',
          'mobile' => 'mobile network settings',
          'airplane' => 'airplane mode settings',
          'sound' => 'sound settings',
          _ => 'location settings',
        }}',
    start: const {'page': 'wifi'},
    fields: const [
      Field(
        'page',
        'Page',
        options: [
          ('wifi', 'Internet'),
          ('bluetooth', 'Bluetooth'),
          ('display', 'Display'),
          ('battery', 'Battery'),
          ('location', 'Location'),
          ('nfc', 'NFC'),
          ('mobile', 'Mobile network'),
          ('airplane', 'Airplane mode'),
          ('sound', 'Sound'),
        ],
      ),
    ],
  ),
];

StepKind? kindOf(Step s) => stepKinds.where((k) => k.type == s.type).firstOrNull;
String sayStep(Step s) => kindOf(s)?.say(s.with_) ?? 'A step from a newer version';

String whenStep(Step s) =>
    [if (s.turn == 1) '1st touch' else if (s.turn == 2) '2nd touch', if (s.from != null && s.to != null) '${minutes(s.from!)} to ${minutes(s.to!)}'].join(', ');

const itemIcons = {
  'link': Icons.public_rounded,
  'text': Icons.notes_rounded,
  'wifi': Icons.wifi_rounded,
  'contact': Icons.person_rounded,
  'call': Icons.call_rounded,
  'mail': Icons.mail_rounded,
  'message': Icons.sms_rounded,
  'map': Icons.near_me_rounded,
  'app': Icons.apps_rounded,
  'chat': Icons.forum_rounded,
  'other': Icons.data_object_rounded,
};
