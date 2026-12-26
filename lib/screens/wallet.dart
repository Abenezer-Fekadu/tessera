import 'package:material_ui/material_ui.dart' hide Step;

import '../core/model.dart';
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'card.dart';
import 'shell.dart';

class WalletTab extends StatefulWidget {
  const WalletTab({super.key, required this.onTouch});
  final VoidCallback onTouch;

  @override
  State<WalletTab> createState() => _WalletTabState();
}

class _WalletTabState extends State<WalletTab> with SingleTickerProviderStateMixin {
  late final _fan = AnimationController(vsync: this, duration: const Duration(milliseconds: 780));
  late final _open = CurvedAnimation(parent: _fan, curve: spring);
  String _look = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fan.value == 0) still(context) ? _fan.value = 1 : _fan.forward();
  }

  @override
  void dispose() {
    _open.dispose();
    _fan.dispose();
    super.dispose();
  }

  bool _fits(SavedCard c) => [c.name, c.note, c.read.title, c.read.subtitle, c.read.chip].any((s) => s.toLowerCase().contains(_look));

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final all = app.wallet;
    final cards = _look.isEmpty ? all : all.where(_fits).toList();
    final rest = still(context);
    final soon = [
      for (final c in all)
        if (c.expires != null && c.expires!.isAfter(app.now()) && c.expires!.difference(app.now()).inDays < 30) c,
    ];
    return TabBody(
      children: [
        Text(all.isEmpty ? 'No cards yet' : 'Cards', style: text.headlineMedium),
        const SizedBox(height: 16),
        if (all.isEmpty) ...[
          IgnorePointer(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: .9,
                child: CardFace(mosaic: Mosaic('tessera', palette: 1), name: 'Your old card', detail: 'With a new job'),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'A card that no longer pays or opens anything still answers the phone. Keep it here and let it start a timer, track your hours or switch the phone to quiet.',
            style: text.bodyLarge!.copyWith(color: ink.soft),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Button('Touch a card', icon: Icons.contactless_rounded, onTap: widget.onTouch),
          ),
        ],
        if (all.length > 5) ...[
          TextField(
            decoration: InputDecoration(
              hintText: 'Search',
              fillColor: ink.sheet,
              prefixIcon: Icon(Icons.search_rounded, color: ink.soft),
            ),
            onChanged: (v) => setState(() => _look = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 16),
        ],
        for (final c in soon)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              children: [
                Line(
                  icon: Icons.event_rounded,
                  title: '${c.name} runs out',
                  detail: 'Valid until ${day(c.expires!, app.now())}',
                  onTap: () => Navigator.push(context, cardRoute(c.read)),
                ),
              ],
            ),
          ),
        if (all.isNotEmpty && cards.isEmpty)
          Padding(
            padding: const EdgeInsets.all(30),
            child: Text('No card with that name', textAlign: TextAlign.center, style: text.bodyMedium),
          ),
        if (cards.isNotEmpty)
          LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              final h = w / 1.586;
              // Each card shows its lower edge, with its name, from under the one before.
              final step = w * .295;
              return AnimatedBuilder(
                animation: _open,
                builder: (context, _) => SizedBox(
                  height: h + step * (cards.length - 1),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final (i, c) in cards.indexed.toList().reversed)
                        AnimatedPositioned(
                          key: ValueKey(c.key),
                          duration: Duration(milliseconds: rest || _fan.isAnimating ? 0 : 480),
                          curve: spring, //
                          left: 0,
                          right: 0,
                          top: step * i * _open.value,
                          child: Press(
                            scale: .98,
                            onTap: () => Navigator.push(context, cardRoute(c.read)), //
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(w * .055),
                                border: Border.all(color: ink.page, width: 3, strokeAlign: BorderSide.strokeAlignOutside),
                              ),
                              child: Hero(tag: 'card:${c.key}', child: CardFace.saved(c)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
