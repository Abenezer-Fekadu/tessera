import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../core/updates.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';

String _size(int bytes) => '${(bytes / 1e6).round()} MB';

/// One line on how things stand.
String updateLine(AppModel app) {
  final u = app.updates;
  return switch (u.state) {
    UpdateState.idle => app.settings.looked == null ? 'Not looked for yet' : 'Up to date when last looked',
    UpdateState.looking => 'Looking…',
    UpdateState.current => 'This is the newest version',
    UpdateState.found => '${u.next!.version} is there, ${_size(u.next!.size)}',
    UpdateState.loading => 'Downloading, ${(u.progress * 100).round()}%',
    UpdateState.ready => u.why == 'permission' ? 'Allow Tessera to install apps, then touch Install' : '${u.next!.version} is ready to install',
    UpdateState.installing => 'Installing…',
    UpdateState.failed => switch (u.why) {
      'private' => 'The releases are not public, so Tessera cannot see them',
      'busy' => 'GitHub is busy. Try again in an hour',
      'offline' => 'GitHub could not be reached',
      'full' => 'There is no room for the download',
      'broken' => 'What came was not right. Try again',
      final w => w,
    },
  };
}

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key});

  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  late final _changes = rootBundle.loadString('CHANGELOG.md').then(readChanges);

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final u = app.updates;
    final s = app.settings;
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final now = app.now();
    String at(DateTime? t) => t == null ? 'Never' : '${day(t, now)}, ${clock(t)}';
    final next = u.next;
    final again = u.state == UpdateState.failed && next != null && u.why != 'private';
    return Frame(
      children: [
        Text('Updates', style: text.headlineMedium),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: ink.sheet, borderRadius: BorderRadius.circular(24)), //
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Text(app.phone.version.isEmpty ? 'Tessera' : app.phone.version, style: text.displayLarge),
                    if (next != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(Icons.arrow_forward_rounded, color: ink.soft),
                      ),
                      Text(next.version, style: text.displayLarge!.copyWith(color: ink.accent)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
                child: Text(updateLine(app), style: text.bodyMedium!.copyWith(color: u.state == UpdateState.failed ? ink.bad : ink.soft)),
              ),
              if (u.state == UpdateState.loading) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: TweenAnimationBuilder(
                    tween: Tween(end: u.progress),
                    duration: Duration(milliseconds: still(context) ? 0 : 300),
                    builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 10, color: ink.accent, backgroundColor: ink.raised),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              switch (u.state) {
                UpdateState.found => Button('Download', icon: Icons.download_rounded, onTap: u.load),
                UpdateState.loading => Button('Stop', quiet: true, onTap: u.stop),
                UpdateState.ready => Button('Install', icon: Icons.system_update_rounded, onTap: u.install),
                UpdateState.failed when again => Button('Try again', icon: Icons.refresh_rounded, onTap: app.lookForUpdate),
                _ => Button('Look now', icon: Icons.refresh_rounded, onTap: u.working ? null : app.lookForUpdate),
              },
            ],
          ),
        ),
        if (next != null && next.notes.isNotEmpty) ...[Heading('New in ${next.version}'), _Notes(next.notes)],
        const Heading('By itself'),
        Panel(
          children: [
            Toggle(title: 'Look for updates', detail: 'Once a day, when you open Tessera', value: s.seek, onChanged: (v) => app.setting((s) => s.seek = v)),
            Toggle(
              title: 'Download and install',
              detail: 'On Wi-Fi. Installs when you leave the app. Android asks the first time, and before version 12 each time',
              value: s.autoUpdate,
              onChanged: (v) => app.setting((s) => s.autoUpdate = v),
            ),
          ],
        ),
        const Heading('About this version'),
        Panel(
          children: [
            _Pair('Version', '${app.phone.version} (${app.phone.build})'),
            _Pair('Updated', at(app.phone.updated)),
            _Pair('First installed', at(app.phone.installed)),
            _Pair('Last looked', at(s.looked)),
            if (next?.date != null) _Pair('${next!.version} came out', day(next.date!, now)),
            Line(icon: Icons.public_rounded, title: 'All versions', detail: 'On GitHub', onTap: () => app.phone.act('link', {'url': Updates.page})),
          ],
        ),
        FutureBuilder(
          future: _changes,
          builder: (context, c) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in c.data ?? const <Release>[]) ...[
                Heading(r.version == app.phone.version ? '${r.version}, this version' : r.version),
                _Notes(r.notes),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Looking for an update asks GitHub for the newest version. Nothing about you or your cards is sent. Android only installs a version that has the same signature as this one, and your cards stay.',
          style: text.bodySmall,
        ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.name, this.value);
  final String name, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    child: Row(
      children: [
        Expanded(
          child: Text(name, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Tones.of(context).soft)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.titleSmall),
        ),
      ],
    ),
  );
}

class _Notes extends StatelessWidget {
  const _Notes(this.notes);
  final List<String> notes;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
    decoration: BoxDecoration(color: Tones.of(context).sheet, borderRadius: BorderRadius.circular(24)), //
    child: Column(
      children: [
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 7, right: 13),
                  decoration: BoxDecoration(color: Tones.of(context).accent, borderRadius: BorderRadius.circular(2)),
                ),
                Expanded(child: Text(n, style: Theme.of(context).textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    ),
  );
}
