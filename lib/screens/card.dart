import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Step;

import '../core/app.dart';
import '../core/card.dart';
import '../core/model.dart';
import '../core/ndef.dart';
import '../core/purse.dart';
import '../ui/bank.dart';
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/steps.dart';
import '../ui/theme.dart';
import 'job.dart';
import 'make.dart';
import 'order.dart';
import 'run.dart';

Route<void> cardRoute(CardRead read, {bool fresh = false}) => _named('card', CardPage(read: read, fresh: fresh));

Route<void> _named(String name, Widget child) => PageRouteBuilder(
  settings: RouteSettings(name: name),
  transitionDuration: const Duration(milliseconds: 520),
  reverseTransitionDuration: const Duration(milliseconds: 340), //
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (_, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(
      parent: a,
      curve: const Interval(0, .6, curve: Curves.easeOut),
    ),
    child: child,
  ),
);

class CardPage extends StatefulWidget {
  const CardPage({super.key, required this.read, this.fresh = false});
  final CardRead read;

  /// It was touched just now, so its picture lays itself.
  final bool fresh;

  @override
  State<CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<CardPage> with TickerProviderStateMixin {
  late final _laid = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000), value: widget.fresh ? 0 : 1);
  late final _turned = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _all = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_laid.value == 0) still(context) ? _laid.value = 1 : _laid.forward();
  }

  @override
  void dispose() {
    _laid.dispose();
    _turned.dispose();
    super.dispose();
  }

  void _turn() {
    final to = _turned.value > .5 ? 0.0 : 1.0;
    still(context) ? _turned.value = to : _turned.animateTo(to, curve: spring);
  }

  Future<void> _keep(AppModel app, {bool job = false}) async {
    final card = app.keep(widget.read, widget.read.title);
    feel(context, Feel.done);
    if (job) {
      await Navigator.push(context, page<void>(JobPage(card: card)));
    } else {
      await _edit(app, card);
    }
  }

  Future<void> _edit(AppModel app, SavedCard card) => sheet(context, (_) => _EditSheet(card: card));

  Future<void> _more(AppModel app, SavedCard? card, CardRead read) => sheet(context, (sheetContext) {
    Widget row(IconData icon, String title, VoidCallback then, {String? detail, Color? tint}) => Line(
      icon: icon,
      title: title,
      detail: detail,
      tint: tint,
      trailing: const SizedBox(),
      onTap: () {
        Navigator.pop(sheetContext);
        then();
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(Icons.copy_rounded, 'Copy the serial number', () {
          app.phone.act('copy', {'text': pairsOf(read)});
          say(context, 'Copied');
        }),
        row(Icons.ios_share_rounded, 'Share the details', () => app.phone.call('send', read.report(hide: app.settings.hide))),
        if (read.ndef != null && read.writable) ...[
          row(Icons.layers_clear_rounded, 'Erase the tag', () async {
            if (await sure(
                  context,
                  title: 'Erase this tag?',
                  text: 'What is written on it is gone afterwards. The tag itself can be used again.',
                  yes: 'Erase',
                ) &&
                mounted) {
              await orderSheet(context, title: 'Ready to erase', done: 'Erased', bytes: emptyNdef);
            }
          }),
          row(Icons.lock_rounded, 'Lock the tag', detail: 'Nobody can change it again, not even you', () async {
            if (await sure(
                  context,
                  title: 'Lock it for good?',
                  text: 'A locked tag can be read for ever and never be written again. No app can undo this.',
                  yes: 'Lock for good',
                ) &&
                mounted) {
              await orderSheet(context, title: 'Ready to lock', done: 'Locked');
            }
          }),
        ],
        // For a sticker on a card that has no radio of its own.
        if (card != null && card.bank == null && read.kind != Kind.bank)
          row(Icons.account_balance_rounded, 'Use it for a bank', () => chooseBank(context, card)),
        if (card != null)
          row(Icons.delete_rounded, 'Remove from my cards', tint: Tones.of(context).bad, () {
            app.forget(card);
            Navigator.pop(context);
            say(context, '${card.name} was removed', action: 'Undo', onAction: () => app.putBack(card));
          }),
      ],
    );
  });

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final card = app.saved(widget.read.key);
    final read = card?.read ?? widget.read;
    final purse = read.purse;
    final facts = read.facts(hide: app.settings.hide);
    final face = card == null ? CardFace.fresh(read, laid: _laid) : CardFace.saved(card, laid: _laid);
    var n = 0;
    return Frame(
      actions: [
        if (card != null) ...[
          Round(
            Icons.push_pin_rounded,
            card.pinned ? 'Unpin' : 'Pin to the top',
            on: card.pinned,
            onTap: () {
              card.pinned = !card.pinned;
              app.changed();
            },
          ),
          Round(Icons.edit_rounded, 'Edit the card', onTap: () => _edit(app, card)),
        ],
        Round(Icons.more_horiz_rounded, 'More', onTap: () => _more(app, card, read)),
      ],
      children: [
        Semantics(
          button: true,
          hint: 'Turns the card over',
          onTap: _turn, //
          child: GestureDetector(
            onTap: _turn,
            child: Hero(
              tag: 'card:${read.key}',
              child: AnimatedBuilder(
                animation: _turned,
                builder: (_, _) {
                  final a = _turned.value * math.pi;
                  final back = a > math.pi / 2;
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0011)
                      ..rotateY(back ? a - math.pi : a), //
                    child: back ? _Back(read: read, mosaic: card == null ? Mosaic(read.key) : Mosaic.of(card), hide: app.settings.hide) : face,
                  );
                },
              ),
            ),
          ),
        ),
        if (read.cut) ...[
          const SizedBox(height: 14),
          _Note(Icons.touch_app_rounded, 'The card moved away early. Touch it again and hold it a moment longer to read the rest.'),
        ],
        if (card?.note.isNotEmpty ?? false) ...[const SizedBox(height: 16), Text(card!.note, style: text.bodyLarge)],
        const SizedBox(height: 18),
        if (card == null)
          Rise(
            order: n++,
            child: Row(
              children: [
                Expanded(
                  child: Button('Keep it', icon: Icons.add_rounded, wide: true, onTap: () => _keep(app)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Button('Give it a job', icon: Icons.bolt_rounded, quiet: true, wide: true, onTap: () => _keep(app, job: true)),
                ),
              ],
            ),
          )
        else
          Rise(
            order: n++,
            child: _Job(card: card),
          ),
        if (card != null && (read.kind == Kind.bank || card.bank != null)) ...[const Heading('Its bank'), Rise(order: n++, child: BankPanel(card))],
        if (!read.unique) ...[
          const SizedBox(height: 12),
          _Note(
            Icons.info_rounded,
            'This card shows a new serial number each time. Tessera can only recognise its model, so another card of the same model will count as this one.',
          ),
        ],
        if (purse != null) ...[
          if (purse.balance != null)
            Rise(
              order: n++,
              child: _Balance(purse: purse, card: card),
            ),
          if (purse.trips.isNotEmpty) ...[
            const Heading('On the card'),
            Rise(
              order: n++,
              child: _Trips(trips: purse.trips, all: _all, onAll: () => setState(() => _all = true)),
            ),
          ],
        ],
        if (card != null && (card.counts.isNotEmpty || card.job.any((s) => s.type == 'count'))) ...[
          const Heading('Counted'),
          Rise(
            order: n++,
            child: _Counts(card: card),
          ),
        ],
        if (read.items.isNotEmpty) ...[
          const Heading('Written on it'),
          Rise(
            order: n++,
            child: Panel(children: [for (final i in read.items) ItemLine(i)]),
          ),
        ],
        if (card != null && (card.shifts.isNotEmpty || card.job.any((s) => s.type == 'clock'))) ...[
          Heading(
            'Time',
            trailing: card.shifts.isEmpty
                ? null
                : Press(
                    onTap: () => app.phone.call('save', {'name': '${card.name}.csv', 'mime': 'text/csv', 'text': AppModel.shiftsCsv(card)}),
                    child: Text('Export', style: text.labelLarge!.copyWith(color: ink.accent)),
                  ),
          ),
          Rise(
            order: n++,
            child: _Hours(card: card),
          ),
        ],
        const Heading('Its chip'),
        Rise(
          order: n++,
          child: _Chip(read: read),
        ),
        const Heading('What it is'),
        Rise(
          order: n++,
          child: Panel(
            children: [
              for (final (k, v) in [
                ...facts.take(6),
                if (purse != null) ...purse.facts,
                if (card != null) ('Touched', card.touches == 1 ? 'Once' : '${card.touches} times'),
                if (card?.expires != null) ('Valid until', day(card!.expires!, DateTime(1900))),
              ])
                _Fact(k, v),
              if (facts.length > 6) _Unfold(title: 'Technical details', children: [for (final (k, v) in facts.skip(6)) _Fact(k, v)]),
              if (read.memory.isNotEmpty)
                _Unfold(
                  title: 'Memory',
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                      child: SelectableText(
                        [for (final (a, b) in read.memory) '$a   $b'].join('\n'),
                        style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.65, color: ink.soft),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String pairsOf(CardRead r) => r.facts().firstWhere((f) => f.$1 == 'Serial number').$2;

class _Back extends StatelessWidget {
  const _Back({required this.read, required this.mosaic, required this.hide});
  final CardRead read;
  final Mosaic mosaic;
  final bool hide;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1.586,
    child: LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        TextStyle s(double size, double o) => TextStyle(
          fontFamily: 'Hanken',
          fontSize: w * size,
          height: 1.3,
          color: Colors.white.withValues(alpha: o),
          decoration: TextDecoration.none,
          fontWeight: FontWeight.w500,
        );
        return MediaQuery.withNoTextScaling(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: w * .055),
              Container(height: w * .1, color: mosaic.colours[0]),
              const Spacer(),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: w * .06),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Serial number', style: s(.036, .7)),
                    FittedBox(child: Text(hide ? '•• •• •• ••' : pairsOf(read), maxLines: 1, style: s(.062, 1))),
                    SizedBox(height: w * .025),
                    Text([read.chip, if (read.maker.isNotEmpty) read.maker].join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: s(.04, .85)),
                    Text('Read ${day(read.time, App.of(context).now()).toLowerCase()} at ${clock(read.time)}', style: s(.04, .85)),
                  ],
                ),
              ),
              SizedBox(height: w * .055),
            ],
          ),
        );
      },
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: ink.accent.withValues(alpha: .1), borderRadius: BorderRadius.circular(18)), //
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: ink.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: ink.text)),
          ),
        ],
      ),
    );
  }
}

class _Job extends StatelessWidget {
  const _Job({required this.card});
  final SavedCard card;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    void edit() => Navigator.push(context, page<void>(JobPage(card: card)));
    if (card.job.isEmpty) {
      return Panel(
        children: [
          Line(
            icon: Icons.bolt_rounded,
            title: 'Give it a job',
            detail: 'Touch the phone with it to start a timer, open an app, track your hours and more',
            onTap: edit,
          ),
        ],
      );
    }
    return Panel(
      lines: false,
      children: [
        for (final s in card.job)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 0),
            child: Row(
              children: [
                Icon(kindOf(s)?.icon ?? Icons.help_rounded, size: 22, color: ink.accent),
                const SizedBox(width: 15),
                Expanded(child: Text(sayStep(s), style: Theme.of(context).textTheme.titleMedium)),
                if (whenStep(s).isNotEmpty) Text(whenStep(s), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Button(
                  'Try it',
                  icon: Icons.play_arrow_rounded,
                  wide: true,
                  onTap: () => Navigator.push(context, page<void>(RunPage(card: card, outside: false, trial: true))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Button('Change', quiet: true, wide: true, onTap: edit)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({required this.purse, this.card});
  final Purse purse;
  final SavedCard? card;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final b = purse.balance!;
    final seen = card?.balances ?? const <(DateTime, int)>[];
    final before = seen.length > 1 ? seen[seen.length - 2] : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 26, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Balance', style: text.bodySmall),
          FittedBox(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(b.number, style: text.displayLarge),
                const SizedBox(width: 8),
                Text(b.currency, style: text.titleLarge!.copyWith(color: Tones.of(context).soft)),
              ],
            ),
          ),
          if (before != null)
            Text(
              '${b.amount > before.$2 ? '+' : ''}${Money(b.amount - before.$2, b.currency, b.digits).number} since ${day(before.$1, App.of(context).now()).toLowerCase()}',
              style: text.bodySmall,
            ),
          if (purse.serial != null && !App.of(context).settings.hide) Text('Card ${purse.serial}', style: text.bodySmall),
        ],
      ),
    );
  }
}

class _Trips extends StatelessWidget {
  const _Trips({required this.trips, required this.all, required this.onAll});
  final List<Trip> trips;
  final bool all;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final now = App.of(context).now();
    return Panel(
      children: [
        for (final t in all ? trips : trips.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title, style: text.titleMedium),
                      if (t.time != null) Text(t.timed ? '${day(t.time!, now)}, ${clock(t.time!)}' : day(t.time!, now), style: text.bodySmall),
                    ],
                  ),
                ),
                if (t.amount != null)
                  Text(
                    '${t.amount!.amount > 0 ? '+' : ''}${t.amount!.number}',
                    style: text.titleMedium!.copyWith(color: t.amount!.amount > 0 ? ink.good : ink.text, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
              ],
            ),
          ),
        if (!all && trips.length > 5) Line(title: 'Show all ${trips.length}', onTap: onAll),
      ],
    );
  }
}

/// Something that was written on a tag, and what can be done with it.
class ItemLine extends StatelessWidget {
  const ItemLine(this.item, {super.key});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final d = item.data;
    final (detail, type, with_) = switch (item.kind) {
      'link' => (d['url'] ?? '', 'link', d),
      'wifi' => ('Wi-Fi${d['security'] == 'open' ? ', open' : ''}. Touch to join', 'wifi', d),
      'contact' => ([d['company'], d['phone'], d['email']].where((s) => s != null && s.isNotEmpty).join(', '), 'contact', d),
      'call' => ('Phone number', 'call', d),
      'mail' => (d['subject']!.isEmpty ? 'Email address' : 'Email: ${d['subject']}', 'link', d),
      'message' => (d['text']!.isEmpty ? 'Text message' : d['text']!, 'message', d),
      'map' => ('Place', 'link', d),
      'app' => ('App', 'app', d),
      'text' => ('Text. Touch to copy', 'copy', {'text': item.title}),
      _ => ('${d['size']} bytes of data for another app', '', d),
    };
    return Line(
      icon: itemIcons[item.kind] ?? Icons.data_object_rounded,
      title: item.title,
      detail: detail, //
      onLongPress: () {
        app.phone.act('copy', {'text': d['url'] ?? item.title});
        say(context, 'Copied');
      },
      onTap: type.isEmpty
          ? null
          : () async {
              final wrong = await app.phone.act(type, with_);
              if (context.mounted && (wrong != null || type == 'copy')) {
                say(
                  context,
                  wrong == null
                      ? 'Copied'
                      : wrong == 'unsafe'
                      ? 'That kind of address is not opened'
                      : 'Nothing on this phone can open that',
                );
              }
            },
    );
  }
}

/// Whether something of one's own can go on the chip, and the way there.
class _Chip extends StatelessWidget {
  const _Chip({required this.read});
  final CardRead read;

  @override
  Widget build(BuildContext context) {
    Future<void> put() async {
      if (read.change == Change.room &&
          !await sure(
            context,
            title: 'Use the free memory?',
            text:
                'Tessera adds a small area to the card for your message. What its issuer stored stays as it is. The message can be changed later, but the area itself stays. Only do this with a card that is yours and no longer needed.',
            yes: 'Go on',
            danger: false,
          )) {
        return;
      }
      if (context.mounted) await Navigator.push(context, page<void>(PutPage(read)));
    }

    final (icon, title, detail) = switch (read.change) {
      Change.yes => (Icons.edit_rounded, 'Put something of yours on it', 'A page, a Wi-Fi, your contact. It replaces what is written now.'),
      Change.room => (Icons.edit_rounded, 'Use its free memory', 'The issuer left room that anyone may use. It can work like a tag for any phone.'),
      Change.locked => (Icons.lock_rounded, 'It was locked', 'What is written on it can be read, and never changed. It can still have a job.'),
      Change.never when read.kind == Kind.bank => (
        Icons.lock_rounded,
        'Only the bank can change it',
        'The secret that pays never leaves the chip. So no app can rewrite it, copy it, or put it in this phone for an ATM or a shop.',
      ),
      Change.never => (
        Icons.lock_rounded,
        'Only its issuer can change it',
        'The chip asks for keys that only they have, also after the card has run out. It can still have a job.',
      ),
    };
    final can = read.change == Change.yes || read.change == Change.room;
    return Panel(
      children: [Line(icon: icon, title: title, detail: detail, onTap: can ? put : null)],
    );
  }
}

class _Counts extends StatelessWidget {
  const _Counts({required this.card});
  final SavedCard card;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final text = Theme.of(context).textTheme;
    final now = app.now();
    final week = DateTime(now.year, now.month, now.day - 6);
    Widget sum(String name, int n) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: text.bodySmall),
          Text('$n', style: text.titleLarge),
        ],
      ),
    );
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [sum('Today', card.countedOn(now)), sum('7 days', card.counts.where((c) => !c.isBefore(week)).length), sum('In all', card.counts.length)],
          ),
        ),
        if (card.counts.isEmpty) const Padding(padding: EdgeInsets.all(18), child: Text('Touch the card to count.')),
        for (final c in card.counts.reversed.take(5))
          Line(
            title: '${day(c, now)}, ${clock(c)}',
            trailing: Press(
              label: 'Remove',
              onTap: () {
                card.counts.remove(c);
                app.changed();
                say(
                  context,
                  'Removed',
                  action: 'Undo',
                  onAction: () {
                    card.counts
                      ..add(c)
                      ..sort();
                    app.changed();
                  },
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(Icons.close_rounded, size: 18, color: Tones.of(context).soft),
              ),
            ),
          ),
      ],
    );
  }
}

class _Hours extends StatelessWidget {
  const _Hours({required this.card});
  final SavedCard card;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final text = Theme.of(context).textTheme;
    final now = app.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final open = card.shifts.where((s) => s.end == null).lastOrNull;
    Widget sum(String name, Duration d) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: text.bodySmall),
          FittedBox(child: Text(span(d), style: text.titleLarge)),
        ],
      ),
    );
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              sum('Today', card.worked(today, today.add(const Duration(days: 1)), now)),
              const SizedBox(width: 12),
              sum('This week', card.worked(monday, now.add(const Duration(days: 7)), now)),
              const SizedBox(width: 12),
              sum('This month', card.worked(DateTime(now.year, now.month), now.add(const Duration(days: 31)), now)),
            ],
          ),
        ),
        if (open != null)
          Line(icon: Icons.timelapse_rounded, title: 'Running since ${clock(open.start)}', detail: 'Touch the card to stop', trailing: const SizedBox()),
        if (card.shifts.isEmpty) const Padding(padding: EdgeInsets.all(18), child: Text('Touch the card to start the clock.')),
        for (final s in card.shifts.reversed.where((s) => s.end != null).take(6))
          Line(
            title: '${day(s.start, now)}, ${clock(s.start)} to ${clock(s.end!)}',
            detail: span(s.length(now)),
            trailing: Press(
              label: 'Remove',
              onTap: () {
                card.shifts.remove(s);
                app.changed();
                say(
                  context,
                  'Removed',
                  action: 'Undo',
                  onAction: () {
                    card.shifts
                      ..add(s)
                      ..sort((a, b) => a.start.compareTo(b.start));
                    app.changed();
                  },
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(Icons.close_rounded, size: 18, color: Tones.of(context).soft),
              ),
            ),
          ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value);
  final String name, value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(name, style: text.bodyMedium!.copyWith(color: Tones.of(context).soft)),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(value, textAlign: TextAlign.end, style: text.labelLarge),
          ),
        ],
      ),
    );
  }
}

class _Unfold extends StatefulWidget {
  const _Unfold({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  State<_Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<_Unfold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Line(
        title: widget.title,
        onTap: () => setState(() => _open = !_open),
        trailing: AnimatedRotation(
          turns: _open ? .5 : 0,
          duration: const Duration(milliseconds: 360),
          curve: spring,
          child: Icon(Icons.expand_more_rounded, color: Tones.of(context).soft),
        ),
      ),
      AnimatedSize(
        duration: Duration(milliseconds: still(context) ? 1 : 420),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _open ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children) : const SizedBox(width: double.infinity),
      ),
    ],
  );
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.card});
  final SavedCard card;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final _name = TextEditingController(text: widget.card.name);
  late final _note = TextEditingController(text: widget.card.note);

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final c = widget.card;
    void set(VoidCallback f) => setState(() {
      f();
      app.changed();
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(
            width: 250,
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: still(context) ? 0 : 420),
              switchInCurve: spring, //
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), child: child),
              ),
              child: CardFace.saved(c, key: ValueKey('${c.palette} ${c.shuffle}')),
            ),
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (v) => set(() => c.name = v.trim().isEmpty ? c.read.title : v.trim()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Note'),
          onChanged: (v) => set(() => c.note = v.trim()),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final (i, (name, colours)) in palettes.indexed)
              Press(
                label: name,
                selected: Mosaic.of(c).colours == colours,
                scale: .85,
                onTap: () => set(() => c.palette = i), //
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 36,
                      height: 36, //
                      decoration: BoxDecoration(
                        color: colours[0],
                        borderRadius: BorderRadius.circular(Mosaic.of(c).colours == colours ? 11 : 18),
                        border: Border.all(
                          color: Mosaic.of(c).colours == colours ? Tones.of(context).text : Colors.transparent,
                          width: 2.5,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Button('New pattern', icon: Icons.auto_awesome_mosaic_rounded, quiet: true, wide: true, onTap: () => set(() => c.shuffle++)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Button(
                c.expires == null ? 'Valid until' : day(c.expires!, DateTime(1900)),
                icon: Icons.event_rounded,
                quiet: true,
                wide: true,
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: c.expires ?? app.now(), firstDate: DateTime(2000), lastDate: DateTime(2060));
                  if (d != null && mounted) set(() => c.expires = d);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Button('Done', onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
