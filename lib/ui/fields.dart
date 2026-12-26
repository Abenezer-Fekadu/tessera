import 'package:material_ui/material_ui.dart';

import '../core/phone.dart';
import 'parts.dart';
import 'steps.dart';
import 'theme.dart';

/// Shows [fields] and writes what is filled in straight into [values].
class Form2 extends StatefulWidget {
  const Form2({super.key, required this.fields, required this.values, required this.onChanged});
  final List<Field> fields;
  final Map<String, dynamic> values;
  final VoidCallback onChanged;

  @override
  State<Form2> createState() => _Form2State();
}

class _Form2State extends State<Form2> {
  late final _text = {
    for (final f in widget.fields)
      if (f.options == null) f.key: TextEditingController(text: '${widget.values[f.key] ?? ''}'),
  };

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _put(String key, String value) {
    widget.values[key] = value;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final f in widget.fields) ...[
        if (f.options != null)
          Choice<String>(options: f.options!, value: '${widget.values[f.key]}', onChanged: (v) => setState(() => _put(f.key, v)))
        else
          TextField(
            controller: _text[f.key],
            keyboardType: f.lines > 1 ? TextInputType.multiline : f.keyboard,
            minLines: f.lines,
            maxLines: f.lines == 1 ? 1 : 6, //
            autocorrect: f.keyboard == TextInputType.text && f.key != 'password',
            textCapitalization: f.key == 'text' || f.key == 'subject' ? TextCapitalization.sentences : TextCapitalization.none,
            decoration: InputDecoration(labelText: f.label, hintText: f.hint, alignLabelWithHint: true),
            onChanged: (v) => _put(f.key, v),
          ),
        const SizedBox(height: 12),
      ],
    ],
  );
}

Future<PhoneApp?> pickApp(BuildContext context) {
  final apps = App.read(context).phone.apps();
  var look = '';
  return sheet<PhoneApp>(
    context,
    (context) => StatefulBuilder(
      builder: (context, set) => FutureBuilder(
        future: apps,
        builder: (context, s) {
          final found = [
            for (final a in s.data ?? const <PhoneApp>[])
              if (a.name.toLowerCase().contains(look)) a,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Choose an app', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 14),
              TextField(
                decoration: const InputDecoration(hintText: 'Search', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (v) => set(() => look = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: MediaQuery.sizeOf(context).height * .5,
                child: !s.hasData
                    ? const Center(child: CircularProgressIndicator())
                    : found.isEmpty
                    ? Center(child: Text('No app with that name', style: Theme.of(context).textTheme.bodySmall))
                    : ListView.builder(
                        itemCount: found.length,
                        itemBuilder: (context, i) => Press(
                          onTap: () => Navigator.pop(context, found[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                if (found[i].icon != null)
                                  Image.memory(found[i].icon!, width: 38, height: 38, gaplessPlayback: true)
                                else
                                  const SizedBox(width: 38, height: 38),
                                const SizedBox(width: 14),
                                Expanded(child: Text(found[i].name, style: Theme.of(context).textTheme.titleMedium)),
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
    ),
  );
}
