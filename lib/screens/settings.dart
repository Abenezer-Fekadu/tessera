import 'package:material_ui/material_ui.dart';

import '../ui/parts.dart';
import '../ui/theme.dart';
import '../core/updates.dart';
import 'shell.dart';
import 'updates.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final s = app.settings;
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return TabBody(
      children: [
        Text('Settings', style: text.headlineMedium),
        const Heading('Look'),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: ink.sheet, borderRadius: BorderRadius.circular(24)), //
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Choice<String>(
                options: const [('system', 'Auto'), ('light', 'Light'), ('dark', 'Dark'), ('black', 'Black')],
                value: s.look,
                onChanged: (v) => app.setting((s) => s.look = v),
              ),
              const SizedBox(height: 14),
              Wrap(
                children: [
                  for (final (i, (name, colour)) in accents.indexed)
                    Press(
                      label: name,
                      selected: s.accent == i,
                      scale: .85,
                      onTap: () => app.setting((s) => s.accent = i), //
                      child: SizedBox.square(
                        dimension: 48,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: colour,
                              borderRadius: BorderRadius.circular(s.accent == i ? 10 : 17),
                              border: Border.all(color: s.accent == i ? ink.text : Colors.transparent, width: 2.5, strokeAlign: BorderSide.strokeAlignOutside),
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
        const SizedBox(height: 10),
        Panel(
          children: [
            Toggle(
              title: 'Movement',
              detail: 'Off also when Android is set to remove animations',
              value: s.motion,
              onChanged: (v) => app.setting((s) => s.motion = v),
            ),
            Toggle(title: 'Vibration', value: s.haptics, onChanged: (v) => app.setting((s) => s.haptics = v)),
            Toggle(title: 'Sound when a card is found', value: s.sound, onChanged: (v) => app.setting((s) => s.sound = v)),
          ],
        ),
        const Heading('Touching'),
        Panel(
          children: [
            Toggle(
              title: 'Answer cards from outside the app',
              detail: 'Cards do their job while the phone is unlocked and Tessera is closed',
              value: s.background,
              onChanged: (v) => app.setting((s) => s.background = v),
            ),
            Toggle(title: 'Ask before a job runs', value: s.askFirst, onChanged: (v) => app.setting((s) => s.askFirst = v)),
            Toggle(
              title: 'Open links at once',
              detail: 'Otherwise you see the address first, which is safer with tags you do not know',
              value: s.openLinks,
              onChanged: (v) => app.setting((s) => s.openLinks = v),
            ),
            Toggle(
              title: 'Read the whole memory',
              detail: 'Shows every byte that a tag gives away. Takes a second longer',
              value: s.deep,
              onChanged: (v) => app.setting((s) => s.deep = v),
            ),
          ],
        ),
        const Heading('Privacy'),
        Panel(
          children: [
            Toggle(title: 'Keep a history', detail: 'Switching it off clears it', value: s.history, onChanged: (v) => app.setting((s) => s.history = v)),
            Toggle(title: 'Hide serial numbers', detail: 'For showing the app to others', value: s.hide, onChanged: (v) => app.setting((s) => s.hide = v)),
          ],
        ),
        const Heading('Your data'),
        Panel(
          children: [
            Line(
              icon: Icons.save_alt_rounded,
              title: 'Save a backup',
              detail: 'Cards, jobs, hours, history and settings, in one file',
              onTap: () async {
                final now = app.now();
                final r = await app.phone.call<String>('save', {
                  'name': 'tessera-${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}.json',
                  'mime': 'application/json',
                  'text': app.backup(),
                });
                if (context.mounted && r != null) say(context, r == 'saved' ? 'Backup saved' : 'The file could not be written');
              },
            ),
            Line(
              icon: Icons.settings_backup_restore_rounded,
              title: 'Restore a backup',
              detail: 'Adds to what is here',
              onTap: () async {
                final t = await app.phone.call<String>('load');
                if (t == null || !context.mounted) return;
                final n = app.restore(t);
                say(
                  context,
                  n == null
                      ? 'That file is not a Tessera backup'
                      : n == 1
                      ? '1 card restored'
                      : '$n cards restored',
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: EdgeInsets.zero,
          child: Text('A backup is not encrypted. It holds the passwords of any Wi-Fi in your jobs or on your tags.', style: text.bodySmall),
        ),
        const Heading('Tessera'),
        Panel(
          children: [
            Line(
              icon: Icons.system_update_rounded,
              title: 'Updates',
              detail: updateLine(app),
              trailing: const {UpdateState.found, UpdateState.ready}.contains(app.updates.state)
                  ? Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: ink.accent, shape: BoxShape.circle),
                    )
                  : null,
              onTap: () => Navigator.push(context, page<void>(const UpdatesPage())),
            ),
            Line(
              icon: Icons.shield_rounded,
              title: 'What it does with your cards',
              onTap: () => sheet<void>(
                context,
                (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Your cards stay here', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 12),
                    for (final t in const [
                      'Tessera has no account and no server. What it reads stays on this phone. It goes online only when a job of yours calls a web address, and to ask GitHub for a new version of itself. You can switch that off.',
                      'It reads what a card tells anyone who asks. It does not break keys, and it cannot copy a bank, travel or access card.',
                      'Many bank cards show a new serial number each time. To know yours again, Tessera turns its number into a fingerprint that cannot be turned back. The number is never shown or stored.',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(t, style: Theme.of(context).textTheme.bodyMedium),
                      ),
                    const SizedBox(height: 8),
                    Button('Close', quiet: true, onTap: () => Navigator.pop(context)),
                  ],
                ),
              ),
            ),
            Line(
              icon: Icons.description_rounded,
              title: 'Licences',
              detail: app.phone.version.isEmpty ? null : 'Version ${app.phone.version}',
              onTap: () => showLicensePage(context: context, applicationName: 'Tessera', applicationVersion: app.phone.version),
            ),
          ],
        ),
      ],
    );
  }
}
