import 'package:material_ui/material_ui.dart' hide Step;

import '../core/banks.dart';
import '../core/model.dart';
import '../core/runner.dart';
import 'fields.dart';
import 'parts.dart';
import 'theme.dart';

/// Asks which bank [card] is from and takes over its name, its code and its colour. False when nothing was chosen.
Future<bool> chooseBank(BuildContext context, SavedCard card) async {
  var look = '';
  final b = await sheet<Bank>(
    context,
    (context) => StatefulBuilder(
      builder: (context, set) {
        final found = [
          for (final b in banks)
            if ('${b.name} ${b.short}'.toLowerCase().contains(look)) b,
          if (look.isEmpty || 'another bank'.contains(look)) const Bank('other', 'Another bank', '', 6),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Which bank is it from?', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 14),
            TextField(
              decoration: const InputDecoration(hintText: 'Search', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => set(() => look = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * .5,
              child: found.isEmpty
                  ? Center(child: Button('Another bank', quiet: true, onTap: () => Navigator.pop(context, const Bank('other', 'Another bank', '', 6))))
                  : ListView.builder(
                      itemCount: found.length,
                      itemBuilder: (context, i) => Press(
                        onTap: () => Navigator.pop(context, found[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Expanded(child: Text(found[i].name, style: Theme.of(context).textTheme.titleMedium)),
                              const SizedBox(width: 10),
                              Text(found[i].code, style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    ),
  );
  if (b == null || !context.mounted) return false;
  final before = bankOf(card.bank);
  // A name or a colour that someone chose stays.
  final named = card.name != card.read.title && card.name != before?.short;
  if (b.id != 'other' && !named) card.name = b.short;
  if (b.id != 'other' && (card.palette == null || card.palette == before?.palette)) card.palette = b.palette;
  if (card.bank != b.id) {
    card
      ..bankCode = b.code
      ..bankApp = null;
  }
  card.bank = b.id;
  App.read(context).changed();
  return true;
}

Future<void> editCode(BuildContext context, SavedCard card) async {
  final given = bankOf(card.bank)?.code ?? '';
  final field = TextEditingController(text: card.bankCode);
  await sheet<void>(
    context,
    (context) => StatefulBuilder(
      builder: (context, set) {
        final typed = field.text.replaceAll(' ', '');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('The code of its menu', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              given.isEmpty
                  ? 'The short code that the bank gives for banking by phone. It is on its website, or ask a branch.'
                  : 'The bank gives $given on its website. Codes can change, so type another one if the bank tells you to.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: field,
              keyboardType: TextInputType.phone,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Code', hintText: '*123#'),
              onChanged: (_) => set(() {}),
            ),
            const SizedBox(height: 16),
            Button(
              'Save',
              onTap: typed.isNotEmpty && !isCode(typed)
                  ? null
                  : () {
                      card.bankCode = typed;
                      App.read(context).changed();
                      Navigator.pop(context);
                    },
            ),
          ],
        );
      },
    ),
  );
}

/// The ways to the bank that are filled in, as steps of a job.
List<(String, String, Step)> bankSteps(SavedCard card) {
  final name = bankOf(card.bank)?.short ?? 'The bank';
  return [
    if (card.bankCode.isNotEmpty) ('$name menu', 'Puts ${card.bankCode} in the dialler. No internet needed', Step('call', {'number': card.bankCode})),
    if (card.bankApp case final Map a) ('$name app', 'Opens ${a['name']}', Step('app', {'package': a['package'], 'name': a['name']})),
  ];
}

/// The bank of a card: its menu, its app, and both of them by touch.
class BankPanel extends StatelessWidget {
  const BankPanel(this.card, {super.key});
  final SavedCard card;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final ink = Tones.of(context);
    if (card.bank == null) {
      return Panel(
        children: [
          Line(
            icon: Icons.account_balance_rounded,
            title: 'Which bank is it from?',
            detail: 'Then its menu and its app are one touch away',
            onTap: () => chooseBank(context, card),
          ),
        ],
      );
    }
    Future<void> go(Step s) async {
      final wrong = await app.phone.act(s.type, s.with_);
      if (wrong != null && context.mounted) say(context, reasons[wrong] ?? wrong);
    }

    Future<void> pick() async {
      final a = await pickApp(context);
      if (a == null) return;
      card.bankApp = {'package': a.package, 'name': a.name};
      app.changed();
    }

    Widget change(VoidCallback then, String label) => Press(
      label: label,
      onTap: then,
      child: SizedBox.square(dimension: 40, child: Icon(Icons.edit_rounded, size: 19, color: ink.soft)),
    );
    final steps = bankSteps(card);
    bool same(Step a, Step b) => a.type == b.type && a.with_['number'] == b.with_['number'] && a.with_['package'] == b.with_['package'];
    final missing = [
      for (final s in steps)
        if (!card.job.any((j) => same(j, s.$3))) s,
    ];
    return Panel(
      children: [
        Line(
          icon: Icons.account_balance_rounded,
          title: bankOf(card.bank)?.name ?? 'Another bank',
          trailing: change(() => chooseBank(context, card), 'Change the bank'),
        ),
        if (card.bankCode.isEmpty)
          Line(icon: Icons.dialpad_rounded, title: 'Add its code', detail: 'For its menu without internet', onTap: () => editCode(context, card))
        else
          Line(
            icon: Icons.dialpad_rounded,
            title: 'Dial ${card.bankCode}',
            detail: 'Its menu, without internet',
            trailing: change(() => editCode(context, card), 'Change the code'),
            onTap: () => go(Step('call', {'number': card.bankCode})),
          ),
        if (card.bankApp case final Map a)
          Line(
            icon: Icons.apps_rounded,
            title: 'Open ${a['name']}',
            trailing: change(pick, 'Change the app'),
            onTap: () => go(Step('app', Map.of(a.cast<String, dynamic>()))),
          )
        else
          Line(icon: Icons.apps_rounded, title: 'Choose its app', onTap: pick),
        for (final (name, _, step) in missing)
          Line(
            icon: Icons.bolt_rounded,
            title: '$name by touch',
            detail: 'When the card touches the phone',
            trailing: Icon(Icons.add_rounded, color: ink.soft),
            onTap: () {
              // Only one app can be in front, so one way takes the place of the other.
              card.job.removeWhere((j) => steps.any((s) => same(j, s.$3)));
              card.job.add(step);
              app.changed();
              say(context, 'Now touch the phone with the card');
            },
          ),
      ],
    );
  }
}
