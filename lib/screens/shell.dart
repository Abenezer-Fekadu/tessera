import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/card.dart';
import '../core/runner.dart';
import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'card.dart';
import 'make.dart';
import 'run.dart';
import 'settings.dart';
import 'touch.dart';
import 'wallet.dart';

/// Which page is on top, by the name of its route.
class Top extends NavigatorObserver {
  final _names = <Route>[];
  String? get name => _names.isEmpty ? null : _names.last.settings.name;

  @override
  void didPush(Route route, Route? previousRoute) => _names.add(route);
  @override
  void didPop(Route route, Route? previousRoute) => _names.remove(route);
  @override
  void didRemove(Route route, Route? previousRoute) => _names.remove(route);
  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    final i = _names.indexOf(oldRoute!);
    i < 0 ? _names.add(newRoute!) : _names[i] = newRoute!;
  }
}

/// While this is set, the next card goes to it and not to its own page.
void Function(CardRead)? _taker;

/// Asks for one card, and gives it to whoever asked.
Future<CardRead?> takeCard(BuildContext context, {required String title, required String text}) =>
    sheet<CardRead>(context, (_) => _Take(title: title, text: text));

class _Take extends StatefulWidget {
  const _Take({required this.title, required this.text});
  final String title, text;
  @override
  State<_Take> createState() => _TakeState();
}

class _TakeState extends State<_Take> {
  void _got(CardRead r) {
    feel(context, Feel.done);
    Navigator.pop(context, r);
  }

  @override
  void initState() {
    super.initState();
    _taker = _got;
  }

  @override
  void dispose() {
    if (_taker == _got) _taker = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 230, child: Waiting(near: AlwaysStoppedAnimation(0))),
      const SizedBox(height: 14),
      Text(widget.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6),
      Text(
        widget.text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Tones.of(context).soft),
      ),
      const SizedBox(height: 22),
      Button('Cancel', quiet: true, wide: true, onTap: () => Navigator.pop(context)),
    ],
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.top});
  final Top top;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final _seen = {0};
  final _listening = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    _listening.add(App.read(context).phone.cards.listen((c) => _card(c.$1, c.$2)));
  }

  @override
  void dispose() {
    for (final l in _listening) {
      l.cancel();
    }
    super.dispose();
  }

  void _card(Map raw, bool outside) {
    if (!mounted) return;
    final app = App.read(context);
    final read = CardRead(raw, app.now());
    final taker = _taker;
    if (taker != null) {
      _taker = null;
      return taker(read);
    }
    // Someone who is filling something in does not lose it to a card that lies near.
    final top = widget.top.name;
    final free = top == '/' || top == 'card' || top == 'run';
    if (!free && !outside) return;
    final card = app.touched(read);
    final navigator = Navigator.of(context);
    final Route<void> route;
    if (card != null && card.job.isNotEmpty) {
      // A job that is being done is not started again on top of itself.
      if (top == 'run') return;
      route = PageRouteBuilder(
        settings: const RouteSettings(name: 'run'),
        transitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) => RunPage(card: card, outside: outside),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      );
    } else {
      feel(context, Feel.medium);
      final first = read.items.firstOrNull;
      if (app.settings.openLinks && first?.kind == 'link') {
        app.phone.act('link', first!.data).then((wrong) => mounted && wrong != null ? say(context, reasons[wrong] ?? wrong) : null);
      }
      route = cardRoute(read, fresh: true);
    }
    free ? navigator.pushAndRemoveUntil(route, (r) => r.isFirst) : navigator.push(route);
  }

  void _go(int i) => setState(() {
    _tab = i;
    _seen.add(i);
  });

  @override
  Widget build(BuildContext context) {
    final tabs = [const TouchTab(), WalletTab(onTouch: () => _go(0)), const MakeTab(), const SettingsTab()];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barsFor(Theme.of(context)),
      child: PopScope(
        canPop: _tab == 0,
        onPopInvokedWithResult: (did, _) => did ? null : _go(0),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              for (final (i, t) in tabs.indexed)
                if (_seen.contains(i))
                  Positioned.fill(
                    child: _Tab(on: i == _tab, child: t),
                  ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _Bar(tab: _tab, onTab: _go),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the four pages. The one that is left goes first and quickly, the next one comes after it, and what is not
/// shown is not there at all: it is not drawn, takes no touches and stands still.
class _Tab extends StatefulWidget {
  const _Tab({required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    reverseDuration: const Duration(milliseconds: 90), //
  );
  late final _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(.19, .6, curve: Curves.easeOut),
    reverseCurve: Curves.linear,
  );
  late final _rise = CurvedAnimation(
    parent: _c,
    curve: const Interval(.19, 1, curve: spring),
    reverseCurve: const Threshold(0),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(_Tab old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _move();
  }

  void _move() {
    if (still(context)) {
      _c.value = widget.on ? 1 : 0;
    } else {
      widget.on ? _c.forward() : _c.reverse();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    _rise.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => Offstage(
      offstage: !widget.on && _c.isDismissed,
      child: Opacity(
        opacity: _fade.value.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, 22 * (1 - _rise.value)), child: child),
      ),
    ),
    child: IgnorePointer(
      ignoring: !widget.on,
      child: ExcludeSemantics(
        excluding: !widget.on,
        child: TickerMode(enabled: widget.on, child: widget.child),
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;

  static const _tabs = [(Icons.contactless_rounded, 'Touch'), (Icons.style_rounded, 'Cards'), (Icons.edit_square, 'Make'), (Icons.tune_rounded, 'Settings')];

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.page.withValues(alpha: 0), ink.page],
          stops: const [0, .6],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 26, 20, 14 + MediaQuery.paddingOf(context).bottom),
        child: Center(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            height: 66,
            padding: const EdgeInsets.all(6), //
            decoration: BoxDecoration(
              color: ink.sheet,
              borderRadius: BorderRadius.circular(33),
              border: Border.all(color: ink.line),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  alignment: Alignment(-1 + tab * 2 / 3, 0),
                  duration: Duration(milliseconds: still(context) ? 0 : 560),
                  curve: const Spring(.74), //
                  child: FractionallySizedBox(
                    widthFactor: .25,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: ink.accent, borderRadius: BorderRadius.circular(27)),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, (icon, name)) in _tabs.indexed)
                      Expanded(
                        child: Press(
                          selected: i == tab,
                          label: name,
                          scale: .9,
                          onTap: () => onTab(i), //
                          child: ExcludeSemantics(
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.15,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(icon, size: 22, color: i == tab ? ink.onAccent : ink.soft),
                                  const SizedBox(height: 2),
                                  AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 220),
                                    style: Theme.of(context).textTheme.labelSmall!.copyWith(height: 1.15, color: i == tab ? ink.onAccent : ink.soft),
                                    child: Text(name, maxLines: 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The scrolling body of a tab, with room for the bar.
class TabBody extends StatelessWidget {
  const TabBody({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(padding: EdgeInsets.fromLTRB(20, 22, 20, 124 + MediaQuery.paddingOf(context).bottom), children: children),
      ),
    ),
  );
}
