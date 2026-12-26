import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../ui/mosaic.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';

const _why = {
  'readonly': ('This tag is locked', 'Nothing can be written on it any more. Try another one.'),
  'small': ('Too much for this tag', 'Use a tag with more room, or shorten what you write.'),
  'lost': ('The tag moved away', 'Hold it still until the phone says it is done.'),
  'unsupported': ('This card takes no messages', 'Bank, travel and access cards cannot be written. You can still give them a job.'),
  'verify': ('It did not stick', 'The tag says something else than what was written. Try again, or take another one.'),
  'other': ('That is another card', 'Hold the one that you chose. Nothing was changed on this one.'),
  'closed': ('The card does not allow it', 'Whoever issued it kept its memory for themselves. You can still give it a job.'),
  'nolock': ('It cannot be locked', 'This tag has no lock, and it was not locked.'),
};

/// Waits for a tag, does [order] to it and says how it went. Gives back how many tags worked.
Future<int> orderSheet(
  BuildContext context, {
  required String title,
  required String done,
  Uint8List? bytes,
  bool lock = false,
  bool again = false,
  String? only,
  bool area = false,
}) async =>
    await sheet<int>(
      context,
      (_) => _Order(
        title: title,
        done: done,
        order: {'op': bytes == null ? 'lock' : 'write', 'bytes': bytes, 'lock': lock, 'again': again, 'only': only, 'area': area},
      ),
    ) ??
    0;

class _Order extends StatefulWidget {
  const _Order({required this.title, required this.done, required this.order});
  final String title, done;
  final Map<String, Object?> order;

  @override
  State<_Order> createState() => _OrderState();
}

class _OrderState extends State<_Order> with SingleTickerProviderStateMixin {
  late final _phone = App.read(context).phone;
  late final _near = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 700));
  final _listening = <StreamSubscription>[];
  int _count = 0;
  bool _good = false;
  (String, String)? _wrong;

  bool get _again => widget.order['again'] == true;

  @override
  void initState() {
    super.initState();
    _phone.call('order', widget.order);
    _listening.add(_phone.touched.listen((_) => _near.forward()));
    _listening.add(
      _phone.written.listen((m) {
        if (!mounted) return;
        final ok = m['ok'] == true;
        feel(context, ok ? Feel.done : Feel.wrong);
        setState(() {
          _good = ok;
          _wrong = ok ? null : _why[m['why']] ?? _why['unsupported'];
          if (ok) _count++;
        });
        if (ok && !_again) {
          Future.delayed(const Duration(milliseconds: 1500), () {
            // Not when it was closed by hand a moment ago: that would close the page below as well.
            if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context, _count);
          });
        } else {
          _near.reverse();
        }
      }),
    );
  }

  @override
  void dispose() {
    _phone.call('order');
    for (final l in _listening) {
      l.cancel();
    }
    _near.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final (title, detail) =
        _wrong ??
        (_good
            ? (widget.done, _again ? '$_count so far. Hold the next one.' : 'It was read back and is right.')
            : (
                widget.title,
                widget.order['lock'] == true || widget.order['op'] == 'lock'
                    ? 'Hold the tag to the back of the phone. Locking cannot be undone.'
                    : 'Hold the tag to the back of the phone.',
              ));
    return Column(
      children: [
        SizedBox(
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Waiting(near: _near, asleep: _phone.state != 'on'),
              AnimatedScale(
                scale: _good || _wrong != null ? 1 : 0,
                duration: Duration(milliseconds: still(context) ? 0 : 520),
                curve: lively, //
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _wrong != null ? ink.bad : ink.good),
                  child: Icon(_wrong != null ? Icons.close_rounded : Icons.check_rounded, size: 44, color: ink.sheet),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Text(title, textAlign: TextAlign.center, style: text.headlineSmall),
        ),
        const SizedBox(height: 6),
        Text(
          _phone.state == 'on' ? detail : 'NFC is off. Switch it on in the settings of the phone.',
          textAlign: TextAlign.center,
          style: text.bodyMedium!.copyWith(color: ink.soft),
        ),
        const SizedBox(height: 22),
        Button(_count > 0 ? 'Done' : 'Cancel', quiet: true, wide: true, onTap: () => Navigator.pop(context, _count)),
      ],
    );
  }
}
