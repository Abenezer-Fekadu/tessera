import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/card.dart';
import '../core/ndef.dart';
import '../ui/fields.dart';
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/steps.dart';
import '../ui/theme.dart';
import 'order.dart';
import 'shell.dart';

class MakeKind {
  const MakeKind(this.kind, this.name, this.about, this.fields);
  final String kind, name, about;
  final List<Field> fields;
}

const _number = Field('number', 'Number', keyboard: TextInputType.phone, needed: true);
const _kinds = [
  MakeKind('link', 'Page', 'Opens a web page', [Field('url', 'Address', hint: 'example.org', keyboard: TextInputType.url)]),
  MakeKind('wifi', 'Wi-Fi', 'Guests touch it to join', [Field('name', 'Network'), Field('password', 'Password', hint: '8 letters or more, or empty')]),
  MakeKind('contact', 'Contact', 'Your card, without paper', [
    Field('name', 'Name'),
    Field('phone', 'Phone', keyboard: TextInputType.phone),
    Field('email', 'Email', keyboard: TextInputType.emailAddress),
    Field('company', 'Company'),
    Field('site', 'Web page', keyboard: TextInputType.url),
  ]),
  MakeKind('text', 'Text', 'A note on a thing', [Field('text', 'Text', lines: 4)]),
  MakeKind('call', 'Call', 'Dials a number', [_number]),
  MakeKind('message', 'Message', 'A text ready to send', [_number, Field('text', 'Message', lines: 3)]),
  MakeKind('mail', 'Email', 'Starts an email', [Field('to', 'To', keyboard: TextInputType.emailAddress), Field('subject', 'Subject')]),
  MakeKind('map', 'Place', 'Opens the map', [Field('place', 'Place or address')]),
  MakeKind('app', 'App', 'Opens an app', []),
  MakeKind('chat', 'Chat', 'Opens a conversation with you', [
    Field('app', 'App', options: chatApps),
    Field('to', 'Name or number', hint: '+251 91 123 4567'),
    Field('text', 'First message', lines: 2),
  ]),
];

/// Chooses what goes on one card, and writes it.
class PutPage extends StatelessWidget {
  const PutPage(this.card, {super.key});
  final CardRead card;

  @override
  Widget build(BuildContext context) => Frame(
    children: [
      Text('What goes on it?', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 18),
      Panel(
        children: [
          for (final k in _kinds)
            Line(
              icon: itemIcons[k.kind],
              title: k.name,
              detail: k.about,
              onTap: () => Navigator.push(context, page<void>(MakePage(k, card: card))),
            ),
        ],
      ),
    ],
  );
}

class MakeTab extends StatelessWidget {
  const MakeTab({super.key});

  Future<void> _copy(BuildContext context) async {
    final read = await takeCard(context, title: 'Hold the tag to copy', text: 'Its message is copied, not its serial number.');
    if (read == null || !context.mounted) return;
    if (read.records.isEmpty) return say(context, 'There is nothing written on it to copy');
    await orderSheet(context, title: 'Now hold an empty tag', done: 'Copied', bytes: Uint8List.fromList(read.message), again: true);
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return TabBody(
      children: [
        Text('Make a tag', style: text.headlineMedium),
        const SizedBox(height: 4),
        Text('Any phone can read it, without an app.', style: text.bodyMedium!.copyWith(color: ink.soft)),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, box) {
            final large = MediaQuery.textScalerOf(context).scale(10) > 12.5;
            final columns = box.maxWidth > 520
                ? 4
                : large
                ? 2
                : 3;
            final w = (box.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (i, k) in _kinds.indexed)
                  Rise(
                    order: i,
                    child: Press(
                      onTap: () => Navigator.push(context, page<void>(MakePage(k))),
                      child: Container(
                        width: w,
                        constraints: BoxConstraints(minHeight: w * .92),
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(color: ink.sheet, borderRadius: BorderRadius.circular(24)), //
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(itemIcons[k.kind], color: ink.accent, size: 27),
                            const SizedBox(height: 16),
                            Text(k.name, style: text.titleMedium),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const Heading('With a tag you have'),
        Panel(
          children: [
            Line(icon: Icons.copy_all_rounded, title: 'Copy a tag', detail: 'Onto as many others as you like', onTap: () => _copy(context)),
            Line(
              icon: Icons.layers_clear_rounded,
              title: 'Erase',
              detail: 'Empties a tag so that it can be used again',
              onTap: () => orderSheet(context, title: 'Ready to erase', done: 'Erased', bytes: emptyNdef, again: true),
            ),
            Line(
              icon: Icons.lock_rounded,
              title: 'Lock',
              detail: 'So that nobody can change it',
              onTap: () async {
                if (await sure(
                      context,
                      title: 'Lock it for good?',
                      text: 'A locked tag can be read for ever and never be written again. No app can undo this.',
                      yes: 'Choose the tag',
                    ) &&
                    context.mounted) {
                  await orderSheet(context, title: 'Ready to lock', done: 'Locked');
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

class MakePage extends StatefulWidget {
  const MakePage(this.kind, {super.key, this.card});
  final MakeKind kind;

  /// The one card it is for, when it was chosen from its page.
  final CardRead? card;

  @override
  State<MakePage> createState() => _MakePageState();
}

class _MakePageState extends State<MakePage> {
  late final _values = <String, dynamic>{
    for (final f in widget.kind.fields)
      if (f.options != null) f.key: f.options!.first.$1,
  };
  bool _lock = false, _several = false;

  bool get room => widget.card?.change == Change.room;

  Uint8List? get _bytes {
    final r = recordFor(widget.kind.kind, {for (final e in _values.entries) e.key: '${e.value}'});
    return r == null ? null : encodeNdef([r]);
  }

  Future<void> _write(Uint8List bytes) async {
    FocusScope.of(context).unfocus();
    if (_lock &&
        !await sure(
          context,
          title: 'Lock it for good?',
          text: 'After it is written, the tag can never be changed again. No app can undo this.',
          yes: 'Write and lock',
        )) {
      return;
    }
    if (!mounted) return;
    final card = widget.card;
    // A serial number that changes cannot say which card it is.
    final only = card != null && card.key == 'id:${card.id}' ? card.id : null;
    final n = await orderSheet(
      context,
      title: 'Ready to write',
      done: _lock ? 'Written and locked' : 'Written',
      bytes: bytes,
      lock: _lock,
      again: _several,
      only: only,
      area: room,
    );
    if (n > 1 && mounted) say(context, '$n tags written');
  }

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final bytes = _bytes;
    final card = widget.card;
    // The room for a message on the three common stickers.
    final fits = bytes == null
        ? ''
        : switch (bytes.length) {
            <= 137 => 'Fits on any tag',
            <= 492 => 'Needs an NTAG215 or larger',
            <= 868 => 'Needs an NTAG216',
            _ => 'Too long for common tags',
          };
    return Frame(
      children: [
        Text(widget.kind.name, style: text.headlineMedium),
        const SizedBox(height: 4),
        Text(widget.kind.about, style: text.bodyMedium!.copyWith(color: ink.soft)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
          decoration: BoxDecoration(color: ink.sheet, borderRadius: BorderRadius.circular(24)), //
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Form2(fields: widget.kind.fields, values: _values, onChanged: () => setState(() {})),
              if (widget.kind.kind == 'app')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Button(
                    '${_values['name'] ?? 'Choose an app'}',
                    icon: Icons.apps_rounded,
                    quiet: true,
                    onTap: () async {
                      final a = await pickApp(context);
                      if (a != null && mounted) setState(() => _values.addAll({'package': a.package, 'name': a.name}));
                    },
                  ),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic, //
          child: bytes == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text('${bytes.length} bytes. $fits.', style: text.bodySmall),
                ),
        ),
        const SizedBox(height: 16),
        if (!room)
          Panel(
            children: [
              if (widget.card == null)
                Toggle(
                  title: 'Several in a row',
                  detail: 'Keep writing the same on the next tag',
                  value: _several,
                  onChanged: (v) => setState(() => _several = v),
                ),
              Toggle(
                title: 'Lock after writing',
                detail: 'For tags in public places. Cannot be undone',
                value: _lock,
                onChanged: (v) => setState(() => _lock = v),
              ),
            ],
          ),
        const SizedBox(height: 18),
        Button(card == null ? 'Write to a tag' : 'Write on this card', icon: Icons.nfc_rounded, onTap: bytes == null ? null : () => _write(bytes)),
        if (app.phone.canShare) ...[
          const SizedBox(height: 10),
          Button(
            'Share from this phone',
            icon: Icons.tap_and_play_rounded,
            quiet: true,
            onTap: bytes == null
                ? null
                : () {
                    FocusScope.of(context).unfocus();
                    sheet<void>(context, (_) => _Share(bytes: bytes));
                  },
          ),
        ],
      ],
    );
  }
}

/// The phone is the tag for as long as this is open.
class _Share extends StatefulWidget {
  const _Share({required this.bytes});
  final Uint8List bytes;

  @override
  State<_Share> createState() => _ShareState();
}

class _ShareState extends State<_Share> with SingleTickerProviderStateMixin {
  late final _phone = App.read(context).phone;
  late final _near = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  StreamSubscription? _listening;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _phone.call('share', widget.bytes);
    _listening = _phone.shared.listen((_) {
      if (!mounted || _near.isAnimating) return;
      feel(context, Feel.done);
      setState(() => _count++);
      _near.forward().then((_) => mounted ? _near.reverse() : null);
    });
  }

  @override
  void dispose() {
    _phone.call('share');
    _listening?.cancel();
    _near.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        SizedBox(height: 230, child: Waiting(near: _near)),
        const SizedBox(height: 14),
        Text(_count == 0 ? 'This phone is now the tag' : 'Read by the other phone', textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Hold the two phones back to back. On an iPhone, hold its top edge here.',
          textAlign: TextAlign.center,
          style: text.bodyMedium!.copyWith(color: Tones.of(context).soft),
        ),
        const SizedBox(height: 22),
        Button('Stop sharing', quiet: true, wide: true, onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
