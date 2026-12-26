import 'package:material_ui/material_ui.dart' hide Step;

import '../core/model.dart';
import '../core/runner.dart';
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/steps.dart';
import '../ui/theme.dart';
import 'card.dart';

/// A card does its job. Shows each step as it happens, then gets out of the way.
class RunPage extends StatefulWidget {
  const RunPage({super.key, required this.card, required this.outside, this.trial = false});
  final SavedCard card;

  /// The card was touched while another app was in front.
  final bool outside;

  /// Tried out from the card's page. It counts as no touch, so the turns stay as they are.
  final bool trial;

  @override
  State<RunPage> createState() => _RunPageState();
}

class _RunPageState extends State<RunPage> with SingleTickerProviderStateMixin {
  late final _laid = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final int _turn = nextTurn(widget.card);
  late final List<Step> _steps = dueSteps(widget.card, _turn, App.read(context).now());
  late bool _asking = App.read(context).settings.askFirst && !widget.trial;
  final _result = <int, String?>{};
  int _at = -1;
  bool _over = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      still(context) ? _laid.value = 1 : _laid.forward();
      if (!_asking) _run();
    });
  }

  @override
  void dispose() {
    _laid.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final app = App.read(context);
    final quick = still(context);
    feel(context, Feel.medium);
    setState(() => _asking = false);
    // Before the steps: if one of them leaves the app, the next touch is still the other turn.
    if (!widget.trial && widget.card.alternates) widget.card.turn = _turn;
    app.changed();
    if (!quick) await Future.delayed(const Duration(milliseconds: 260));
    for (final (i, s) in _steps.indexed) {
      if (!mounted) return;
      setState(() => _at = i);
      String? wrong;
      try {
        wrong = await app.runner.run(s, widget.card, app.now());
      } catch (_) {
        wrong = 'failed';
      }
      app.changed();
      if (!mounted) return;
      setState(() => _result[i] = wrong);
      if (!quick) await Future.delayed(const Duration(milliseconds: 170));
    }
    if (!mounted) return;
    final good = _result.values.every((r) => r == null);
    feel(context, good ? Feel.done : Feel.wrong);
    setState(() => _over = true);
    if (!good || _steps.isEmpty || widget.trial || _steps.any((s) => s.type == 'show')) return;
    final opened = _steps.any((s) => opening.contains(s.type));
    await Future.delayed(Duration(milliseconds: opened ? 500 : 1300));
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (widget.outside && widget.card.leave && !opened) await app.phone.call('leave');
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
  }

  String _said(int i) {
    final s = _steps[i];
    if (s.type == 'clock' && _result.containsKey(i) && widget.card.shifts.isNotEmpty) {
      final last = widget.card.shifts.last;
      return last.end == null ? 'Started at ${clock(last.start)}' : 'Stopped after ${span(last.length(last.end!))}';
    }
    if (s.type == 'count' && _result.containsKey(i)) return 'Counted. ${widget.card.countedOn(App.read(context).now())} today';
    if (s.type == 'say' && _result.containsKey(i)) return 'Said “${Runner.fill('${s.with_['text']}', widget.card, App.read(context).now())}”';
    if (s.type == 'show') return '${s.with_['text']}';
    return sayStep(s);
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(26),
              children: [
                CardFace.saved(widget.card, laid: _laid),
                const SizedBox(height: 28),
                if (_steps.isEmpty) Text('Nothing to do at this time of day.', textAlign: TextAlign.center, style: text.bodyLarge),
                for (final (i, s) in _steps.indexed)
                  Rise(
                    order: i,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Mark(
                            icon: kindOf(s)?.icon ?? Icons.help_rounded,
                            state: _result.containsKey(i)
                                ? (_result[i] == null ? 2 : 3)
                                : i == _at
                                ? 1
                                : 0,
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_said(i), style: s.type == 'show' ? text.headlineSmall!.copyWith(height: 1.3) : text.titleMedium),
                                  if (_result[i] case final String w) Text(reasons[w] ?? w, style: text.bodySmall!.copyWith(color: ink.bad)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 26),
                if (_asking) ...[Button('Run', icon: Icons.bolt_rounded, onTap: _run), const SizedBox(height: 10)],
                AnimatedOpacity(
                  opacity: _asking || _over ? 1 : 0,
                  duration: const Duration(milliseconds: 260), //
                  child: Row(
                    children: [
                      Expanded(child: Button(_asking ? 'Not now' : 'Close', quiet: true, onTap: () => Navigator.maybePop(context))),
                      if (!widget.trial) ...[
                        const SizedBox(width: 10),
                        Expanded(child: Button('See the card', quiet: true, onTap: () => Navigator.pushReplacement(context, cardRoute(widget.card.read)))),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.icon, required this.state});
  final IconData icon;

  /// 0 waits, 1 is happening, 2 worked, 3 did not.
  final int state;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final (back, fore, sign) = switch (state) {
      2 => (ink.good, ink.sheet, Icons.check_rounded),
      3 => (ink.bad, ink.sheet, Icons.priority_high_rounded),
      1 => (ink.accent, ink.onAccent, icon),
      _ => (ink.raised, ink.soft, icon),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(state >= 2 ? 20 : 13)), //
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: lively,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(sign, key: ValueKey(sign), color: fore, size: 21),
      ),
    );
  }
}
