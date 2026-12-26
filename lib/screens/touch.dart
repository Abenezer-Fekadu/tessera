import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../core/model.dart' hide Step;
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import '../core/updates.dart';
import 'card.dart';
import 'updates.dart';

class TouchTab extends StatefulWidget {
  const TouchTab({super.key});
  @override
  State<TouchTab> createState() => _TouchTabState();
}

class _TouchTabState extends State<TouchTab> with SingleTickerProviderStateMixin {
  late final _near = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 800));
  final _listening = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    final phone = App.read(context).phone;
    _listening.add(phone.touched.listen((_) => _near.forward()));
    _listening.add(phone.cards.listen((_) => _near.reverse()));
    _listening.add(phone.written.listen((_) => _near.reverse()));
  }

  @override
  void dispose() {
    for (final l in _listening) {
      l.cancel();
    }
    _near.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final on = app.phone.state == 'on';
    final (title, detail) = switch (app.phone.state) {
      'on' => (
        'Hold a card\nto the phone',
        app.cards.isEmpty ? 'Any card with a chip will do, also one that has expired or was closed.' : 'Or a tag, a badge, a ski pass, a sticker.',
      ),
      'off' => ('NFC is off', 'Switch it on and come back. Nothing else is needed.'),
      _ => ('No NFC here', 'This phone cannot read cards. Your saved cards and the settings still work.'),
    };
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 22, 20, 124 + MediaQuery.paddingOf(context).bottom),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (const {UpdateState.found, UpdateState.ready}.contains(app.updates.state)) ...[
                          Panel(
                            children: [
                              Line(
                                icon: Icons.system_update_rounded,
                                title: 'Tessera ${app.updates.next!.version}',
                                detail: app.updates.state == UpdateState.ready ? 'Ready to install' : 'See what is new',
                                onTap: () => Navigator.push(context, page<void>(const UpdatesPage())),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                        ],
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          layoutBuilder: (now, before) => Stack(alignment: Alignment.topLeft, children: [...before, ?now]), //
                          child: Column(
                            key: ValueKey(title),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(header: true, child: Text(title, style: text.displayLarge)),
                              const SizedBox(height: 12),
                              Text(detail, style: text.bodyLarge!.copyWith(color: ink.soft)),
                            ],
                          ),
                        ),
                        if (app.phone.state == 'off') ...[
                          const SizedBox(height: 18),
                          Button('Open the settings', icon: Icons.nfc_rounded, onTap: () => app.phone.call('nfcSettings')),
                        ],
                        SizedBox(
                          height: (box.maxHeight * .44).clamp(220, 420),
                          width: double.infinity,
                          child: Waiting(near: _near, asleep: !on),
                        ),
                        if (on)
                          Center(
                            child: Press(
                              onTap: () => _help(context),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: Text('Nothing happens?', style: text.labelLarge!.copyWith(color: ink.accent)),
                              ),
                            ),
                          ),
                        if (app.history.isNotEmpty) ...[
                          Heading(
                            'Last touched',
                            trailing: app.history.length > 3
                                ? Press(
                                    onTap: () => Navigator.push(context, page<void>(const HistoryPage())),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      child: Text('See all', style: text.labelLarge!.copyWith(color: ink.accent)),
                                    ),
                                  )
                                : null,
                          ),
                          Panel(children: [for (final h in app.history.take(3)) TouchLine(h)]),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

Future<void> _help(BuildContext context) => sheet<void>(
  context,
  (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('When a card stays silent', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 14),
      for (final (icon, t) in const [
        (Icons.touch_app_rounded, 'Slide it slowly over the back of the phone, near the camera first, and hold it still. Take off a thick or metal case.'),
        (Icons.contactless_rounded, 'A bank card needs the sign with four waves. With only the gold contacts it cannot talk to a phone.'),
        (Icons.sell_rounded, 'Such a card can still have a job: stick a blank NFC sticker on it, an NTAG213 for example, and touch that.'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: Tones.of(context).accent),
              const SizedBox(width: 14),
              Expanded(child: Text(t, style: Theme.of(context).textTheme.bodyMedium)),
            ],
          ),
        ),
      const SizedBox(height: 6),
      Button('Close', quiet: true, onTap: () => Navigator.pop(context)),
    ],
  ),
);

class TouchLine extends StatelessWidget {
  const TouchLine(this.touch, {super.key});
  final Touch touch;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final card = app.saved(touch.key);
    final m = card == null ? Mosaic(touch.key) : Mosaic.of(card);
    return Press(
      scale: .985,
      onTap: card == null ? null : () => Navigator.push(context, cardRoute(card.read)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 25,
              decoration: BoxDecoration(color: m.colours[0], borderRadius: BorderRadius.circular(5)),
              alignment: Alignment.centerRight,
              child: Container(
                width: 14,
                decoration: BoxDecoration(
                  color: m.colours[1],
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(5), left: Radius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card?.name ?? touch.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                  Text(touch.what, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(clock(touch.time), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final now = app.now();
    final days = <String, List<Touch>>{};
    for (final h in app.history) {
      days.putIfAbsent(day(h.time, now), () => []).add(h);
    }
    final list = days.entries.toList();
    return Frame(
      actions: [if (app.history.isNotEmpty) Round(Icons.delete_sweep_rounded, 'Clear the history', onTap: () => _clear(context, app))],
      count: list.length + 1,
      builder: (context, i) => i == 0
          ? Text(app.history.isEmpty ? 'Nothing touched yet' : 'Touched', style: Theme.of(context).textTheme.headlineMedium)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(list[i - 1].key),
                Panel(children: [for (final h in list[i - 1].value) TouchLine(h)]),
              ],
            ),
    );
  }

  Future<void> _clear(BuildContext context, AppModel app) async {
    if (!await sure(context, title: 'Clear the history?', text: 'Your cards, their jobs and their hours stay.', yes: 'Clear')) return;
    app.history = [];
    app.changed();
  }
}
