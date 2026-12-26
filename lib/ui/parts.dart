import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Gives a little under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.onTap, this.onLongPress, this.label, this.scale = .965, this.selected});
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final String? label;
  final double scale;
  final bool? selected;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return Semantics(
      button: on,
      selected: widget.selected,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: on,
        mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: on ? (_) => _set(true) : null,
          onTapUp: on ? (_) => _set(false) : null,
          onTapCancel: on ? () => _set(false) : null,
          onTap: widget.onTap == null
              ? null
              : () {
                  feel(context, Feel.light);
                  widget.onTap!();
                },
          onLongPress: widget.onLongPress,
          child: AnimatedScale(
            scale: _down && !still(context) ? widget.scale : 1,
            duration: Duration(milliseconds: _down ? 90 : 420),
            curve: _down ? Curves.easeOut : lively,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class Button extends StatelessWidget {
  const Button(this.text, {super.key, this.icon, this.onTap, this.quiet = false, this.danger = false, this.wide = false});
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool quiet, danger, wide;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final fore = danger
        ? ink.bad
        : quiet
        ? ink.text
        : ink.onAccent;
    return AnimatedOpacity(
      opacity: onTap == null ? .4 : 1,
      duration: const Duration(milliseconds: 180),
      child: Press(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          decoration: BoxDecoration(
            color: danger
                ? ink.bad.withValues(alpha: .13)
                : quiet
                ? ink.raised
                : ink.accent,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 20, color: fore), const SizedBox(width: 9)],
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(color: fore),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round button with only a picture on it. It always says what it does to a screen reader.
class Round extends StatelessWidget {
  const Round(this.icon, this.label, {super.key, this.onTap, this.on = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Press(
        label: label,
        onTap: onTap,
        scale: .88,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 46,
          height: 46, //
          decoration: BoxDecoration(shape: BoxShape.circle, color: on ? ink.accent : ink.sheet),
          child: Icon(icon, size: 21, color: on ? ink.onAccent : ink.text),
        ),
      ),
    );
  }
}

/// A panel of rows with hairlines between them.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.lines = true});
  final List<Widget> children;
  final bool lines;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return Material(
      color: ink.sheet,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias, //
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0 && lines)
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Container(height: 1, color: ink.line),
              ),
            c,
          ],
        ],
      ),
    );
  }
}

class Line extends StatelessWidget {
  const Line({super.key, this.icon, required this.title, this.detail, this.trailing, this.onTap, this.onLongPress, this.tint});
  final IconData? icon;
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap, onLongPress;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return Press(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: .985,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 22, color: tint ?? ink.accent), const SizedBox(width: 15)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium!.copyWith(color: tint)),
                  if (detail != null && detail!.isNotEmpty) Text(detail!, style: text.bodySmall),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ] else if (onTap != null)
              Icon(Icons.chevron_right_rounded, size: 20, color: ink.soft),
          ],
        ),
      ),
    );
  }
}

class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.title, this.detail, required this.value, required this.onChanged, this.icon});
  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: Line(
          icon: icon,
          title: title,
          detail: detail,
          onTap: () => onChanged(!value), //
          trailing: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: 50,
            height: 30,
            padding: const EdgeInsets.all(4), //
            decoration: BoxDecoration(color: value ? ink.accent : ink.soft.withValues(alpha: .3), borderRadius: BorderRadius.circular(15)),
            child: AnimatedAlign(
              duration: Duration(milliseconds: still(context) ? 0 : 420),
              curve: lively,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft, //
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(shape: BoxShape.circle, color: value ? ink.onAccent : ink.sheet),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Choice<T> extends StatelessWidget {
  const Choice({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, name) in options)
          Press(
            selected: v == value,
            onTap: () => onChanged(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11), //
              decoration: BoxDecoration(color: v == value ? ink.accent : ink.raised, borderRadius: BorderRadius.circular(14)),
              child: Text(name, style: Theme.of(context).textTheme.labelLarge!.copyWith(color: v == value ? ink.onAccent : ink.text)),
            ),
          ),
      ],
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 26, 0, 11),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A page that was opened from another one. The way back stays in reach however far it is scrolled.
class Frame extends StatelessWidget {
  const Frame({super.key, this.actions = const [], this.children, this.builder, this.count = 0});
  final List<Widget> actions;
  final List<Widget>? children;
  final IndexedWidgetBuilder? builder;
  final int count;

  @override
  Widget build(BuildContext context) {
    final pad = EdgeInsets.fromLTRB(20, 8, 20, 32 + MediaQuery.paddingOf(context).bottom);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Row(
                    children: [
                      Round(Icons.arrow_back_rounded, 'Back', onTap: () => Navigator.maybePop(context)),
                      const Spacer(),
                      for (final a in actions) Padding(padding: const EdgeInsets.only(left: 8), child: a),
                    ],
                  ),
                ),
                Expanded(
                  child: children != null
                      ? ListView(padding: pad, children: children!)
                      : ListView.builder(padding: pad, itemCount: count, itemBuilder: builder!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Comes up from a little below, one after the other. Only the first time it is built.
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late final _a = CurvedAnimation(parent: _c, curve: spring);
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value > 0 || _wait != null) return;
    if (still(context)) {
      _c.value = 1;
    } else {
      _wait = Timer(Duration(milliseconds: 45 * widget.order.clamp(0, 10)), () => mounted ? _c.forward() : null);
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: CurvedAnimation(parent: _c, curve: const Interval(0, .5)),
    child: AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Transform.translate(offset: Offset(0, 26 * (1 - _a.value)), child: child),
      child: widget.child,
    ),
  );
}

/// Pages rise in and the one behind steps back a little.
Route<T> page<T>(Widget child) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 520),
  reverseTransitionDuration: const Duration(milliseconds: 320),
  pageBuilder: (context, _, _) => child,
  transitionsBuilder: (context, a, b, child) {
    if (still(context)) return FadeTransition(opacity: a, child: child);
    final come = CurvedAnimation(parent: a, curve: spring, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: a,
        curve: const Interval(0, .45, curve: Curves.easeOut),
      ),
      child: AnimatedBuilder(
        animation: come,
        builder: (_, child) => Transform.translate(offset: Offset(0, 60 * (1 - come.value)), child: child),
        child: child,
      ),
    );
  },
);

Future<T?> sheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true, //
  sheetAnimationStyle: still(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: Duration(milliseconds: 460), curve: spring, reverseDuration: Duration(milliseconds: 240)),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(22, 12, 22, 22 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(color: Tones.of(context).line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          builder(context),
        ],
      ),
    ),
  ),
);

void say(BuildContext context, String text, {String? action, VoidCallback? onAction}) {
  final ink = Tones.of(context);
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: ink.text,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)), //
        content: Text(text, style: Theme.of(context).textTheme.titleSmall!.copyWith(color: ink.page)),
        duration: Duration(seconds: action == null ? 3 : 6),
        persist: false,
        action: action == null ? null : SnackBarAction(label: action, textColor: Color.lerp(ink.accent, ink.page, .35), onPressed: onAction!),
      ),
    );
}

Future<bool> sure(BuildContext context, {required String title, required String text, required String yes, bool danger = true}) async =>
    await sheet<bool>(
      context,
      (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(text, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Tones.of(context).soft)),
          const SizedBox(height: 22),
          Button(yes, danger: danger, onTap: () => Navigator.pop(context, true)),
          const SizedBox(height: 10),
          Button('Cancel', quiet: true, onTap: () => Navigator.pop(context, false)),
        ],
      ),
    ) ??
    false;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String clock(DateTime t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
String minutes(int m) => clock(DateTime(2000, 1, 1, m ~/ 60, m % 60));
String day(DateTime t, DateTime now) {
  final d = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inHours / 24;
  return switch (d.round()) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => '${t.day} ${_months[t.month - 1]}${t.year == now.year ? '' : ' ${t.year}'}',
  };
}

String span(Duration d) => d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';
