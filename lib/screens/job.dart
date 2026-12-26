import 'package:material_ui/material_ui.dart' hide Step;

import '../core/card.dart';
import '../core/model.dart';
import '../core/ndef.dart';
import '../ui/bank.dart';
import '../ui/fields.dart';
import '../ui/parts.dart';
import '../ui/steps.dart';
import '../ui/theme.dart';

/// Ready-made jobs, to start from.
final _ideas = <(String, String, List<Step> Function())>[
  ('Work or study hours', 'Touch in, touch out', () => [Step('clock')]),
  (
    'Bedside',
    'Quiet and an alarm at night, back to normal in the morning',
    () => [
      Step('quiet', {'to': 'on'}, 1),
      Step('alarm', {'hour': 7, 'minute': 0, 'label': ''}, 1),
      Step('quiet', {'to': 'off'}, 2),
    ],
  ),
  (
    'Focus',
    'Quiet for 25 minutes',
    () => [
      Step('quiet', {'to': 'on'}, 1),
      Step('timer', {'seconds': 1500, 'label': 'Focus'}, 1),
      Step('quiet', {'to': 'off'}, 2),
    ],
  ),
  (
    'Medicine or a habit',
    'Counts, keeps the time, and tells you how often today',
    () => [
      Step('count'),
      Step('say', {'text': 'Number {count} today'}),
    ],
  ),
  (
    'Night light',
    'The torch, on and off',
    () => [
      Step('torch', {'to': 'toggle'}),
    ],
  ),
];

class JobPage extends StatefulWidget {
  const JobPage({super.key, required this.card});
  final SavedCard card;

  @override
  State<JobPage> createState() => _JobPageState();
}

class _JobPageState extends State<JobPage> {
  List<Step> get _job => widget.card.job;

  void _set(VoidCallback f) {
    setState(f);
    App.read(context).changed();
  }

  Future<void> _add() async {
    final kind = await sheet<StepKind>(
      context,
      (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('What should happen?', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, k) in stepKinds.indexed)
                Rise(
                  order: i ~/ 2,
                  child: Press(
                    onTap: () => Navigator.pop(context, k),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: Tones.of(context).raised, borderRadius: BorderRadius.circular(16)), //
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(k.icon, size: 20, color: Tones.of(context).accent),
                          const SizedBox(width: 9),
                          Flexible(child: Text(k.name, style: Theme.of(context).textTheme.labelLarge)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (kind == null || !mounted) return;
    final step = await _edit(Step(kind.type, Map.of(kind.start)), kind);
    if (step != null) _set(() => _job.add(step));
  }

  Future<Step?> _edit(Step step, StepKind kind, {VoidCallback? remove}) async {
    if (kind.type == 'app' && step.with_.isEmpty) {
      final a = await pickApp(context);
      if (a == null || !mounted) return null;
      step.with_.addAll({'package': a.package, 'name': a.name});
    }
    return sheet<Step>(context, (_) => _StepSheet(step: step.copy(), kind: kind, remove: remove));
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final bank = widget.card.read.kind == Kind.bank || widget.card.bank != null;
    final links = widget.card.read.items.isNotEmpty;
    return Frame(
      children: [
        Text('When ${widget.card.name} touches the phone', style: text.headlineMedium),
        const SizedBox(height: 18),
        if (_job.isNotEmpty)
          Material(
            color: ink.sheet,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias, //
            child: ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false, //
              proxyDecorator: (child, _, a) => ScaleTransition(
                scale: Tween(begin: 1.0, end: 1.03).animate(a),
                child: Material(color: ink.raised, borderRadius: BorderRadius.circular(18), child: child),
              ),
              onReorderItem: (from, to) => _set(() => _job.insert(to, _job.removeAt(from))),
              children: [
                for (final (i, s) in _job.indexed)
                  KeyedSubtree(
                    key: ObjectKey(s),
                    child: Line(
                      icon: kindOf(s)?.icon ?? Icons.help_rounded,
                      title: sayStep(s),
                      detail: whenStep(s), //
                      onTap: () async {
                        final kind = kindOf(s);
                        if (kind == null) return _set(() => _job.removeAt(i));
                        final next = await _edit(s, kind, remove: () => _set(() => _job.remove(s)));
                        if (next != null) _set(() => _job[_job.indexOf(s)] = next);
                      },
                      trailing: _job.length < 2
                          ? null
                          : ReorderableDragStartListener(
                              index: i,
                              child: Semantics(
                                label: 'Move',
                                child: SizedBox.square(dimension: 40, child: Icon(Icons.drag_handle_rounded, color: ink.soft)),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          )
        else
          Panel(
            children: [
              if (bank && bankSteps(widget.card).isEmpty)
                Line(
                  icon: Icons.account_balance_rounded,
                  title: 'Its bank',
                  detail: 'Its menu or its app, by touch',
                  onTap: () async {
                    if (await chooseBank(context, widget.card) && mounted) setState(() {});
                  },
                ),
              for (final (name, detail, step) in bankSteps(widget.card))
                Line(
                  icon: kindOf(step)!.icon,
                  title: name,
                  detail: detail,
                  trailing: Icon(Icons.add_rounded, color: ink.soft),
                  onTap: () => _set(() => _job.add(step)),
                ),
              for (final (name, detail, make) in _ideas)
                Line(
                  icon: kindOf(make().first)!.icon,
                  title: name,
                  detail: detail,
                  trailing: Icon(Icons.add_rounded, color: ink.soft),
                  onTap: () => _set(() => _job.addAll(make())),
                ),
            ],
          ),
        const SizedBox(height: 12),
        Button(_job.isEmpty ? 'Start from nothing' : 'Add a step', icon: Icons.add_rounded, quiet: _job.isEmpty, onTap: _add),
        const SizedBox(height: 22),
        if (_job.isNotEmpty) ...[
          Panel(
            children: [
              Toggle(
                title: 'Go back afterwards',
                detail: 'Return to the app you were in when the job is done',
                value: widget.card.leave,
                onChanged: (v) => _set(() => widget.card.leave = v),
              ),
              if (widget.card.alternates)
                Line(
                  title: 'Next touch: ${widget.card.turn == 1 ? '2nd' : '1st'}',
                  detail: 'Touch here if it has lost count',
                  trailing: Icon(Icons.swap_horiz_rounded, color: ink.soft),
                  onTap: () => _set(() => widget.card.turn = widget.card.turn == 1 ? 2 : 1),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'The phone has to be unlocked. ${links ? 'This tag also has something written on it. Android may open that first, unless Tessera is already open or the tag is erased.' : 'If Android asks which app to use, choose Tessera and Always.'}',
          style: text.bodySmall,
        ),
      ],
    );
  }
}

class _StepSheet extends StatefulWidget {
  const _StepSheet({required this.step, required this.kind, this.remove});
  final Step step;
  final StepKind kind;
  final VoidCallback? remove;

  @override
  State<_StepSheet> createState() => _StepSheetState();
}

class _StepSheetState extends State<_StepSheet> {
  late final _w = widget.step.with_;

  Future<void> _window() async {
    final s = widget.step;
    if (s.from != null) return setState(() => s.from = s.to = null);
    Future<int?> ask(String help, int at) async {
      final t = await showTimePicker(
        context: context,
        helpText: help,
        initialTime: TimeOfDay(hour: at ~/ 60, minute: at % 60),
      );
      return t == null ? null : t.hour * 60 + t.minute;
    }

    final from = await ask('From', 21 * 60);
    if (from == null || !mounted) return;
    final to = await ask('Until', 6 * 60);
    if (to == null || to == from || !mounted) return;
    setState(() {
      s.from = from;
      s.to = to;
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final s = widget.step;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(k.icon, color: Tones.of(context).accent),
            const SizedBox(width: 12),
            Expanded(child: Text(k.name, style: text.headlineSmall)),
          ],
        ),
        if (k.about.isNotEmpty) ...[const SizedBox(height: 8), Text(k.about, style: text.bodySmall)],
        const SizedBox(height: 16),
        Form2(fields: k.fields, values: _w, onChanged: () => setState(() {})),
        if (k.type == 'app')
          Button(
            '${_w['name']}',
            icon: Icons.apps_rounded,
            quiet: true,
            onTap: () async {
              final a = await pickApp(context);
              if (a != null && mounted) setState(() => _w.addAll({'package': a.package, 'name': a.name}));
            },
          ),
        if (k.type == 'volume')
          Row(
            children: [
              Expanded(
                child: Slider(value: (_w['percent'] as int) / 100, divisions: 20, onChanged: (v) => setState(() => _w['percent'] = (v * 100).round())),
              ),
              SizedBox(
                width: 52,
                child: Text('${_w['percent']}%', textAlign: TextAlign.end, style: text.titleMedium),
              ),
            ],
          ),
        if (k.type == 'timer')
          Choice<int>(
            options: const [
              (60, '1 min'),
              (180, '3 min'),
              (300, '5 min'),
              (600, '10 min'),
              (900, '15 min'),
              (1500, '25 min'),
              (2700, '45 min'),
              (3600, '1 h'),
              (7200, '2 h'),
            ],
            value: _w['seconds'] as int,
            onChanged: (v) => setState(() => _w['seconds'] = v),
          ),
        if (k.type == 'alarm')
          Button(
            minutes((_w['hour'] as int) * 60 + (_w['minute'] as int)),
            icon: Icons.schedule_rounded,
            quiet: true,
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: _w['hour'] as int, minute: _w['minute'] as int),
              );
              if (t != null && mounted) setState(() => _w.addAll({'hour': t.hour, 'minute': t.minute}));
            },
          ),
        const SizedBox(height: 10),
        Text('On which touch', style: text.titleSmall),
        const SizedBox(height: 9),
        Choice<int>(options: const [(0, 'Every'), (1, '1st'), (2, '2nd')], value: s.turn, onChanged: (v) => setState(() => s.turn = v)),
        const SizedBox(height: 14),
        Button(
          s.from == null ? 'At any time of day' : '${minutes(s.from!)} to ${minutes(s.to!)}. Touch to clear',
          icon: Icons.schedule_rounded,
          quiet: true,
          onTap: _window,
        ),
        const SizedBox(height: 18),
        Button(
          widget.remove == null ? 'Add' : 'Save',
          onTap: !k.ready(_w)
              ? null
              : () {
                  if (k.type == 'link' || k.type == 'web') _w['url'] = webAddress('${_w['url']}');
                  Navigator.pop(context, s);
                },
        ),
        if (widget.remove != null) ...[
          const SizedBox(height: 10),
          Button(
            'Remove this step',
            danger: true,
            onTap: () {
              Navigator.pop(context);
              widget.remove!();
            },
          ),
        ],
      ],
    );
  }
}
