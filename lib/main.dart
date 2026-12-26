import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app.dart';
import 'core/phone.dart';
import 'screens/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [('Hanken Grotesk', 'HankenGrotesk'), ('Bricolage Grotesque', 'BricolageGrotesque')]) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/fonts/$file-OFL.txt'));
    }
  });
  final model = AppModel(Phone());
  // The screen is there before the first card is let in, so that a card that opened the app finds someone to talk to.
  final loaded = ValueNotifier(false);
  runApp(
    ValueListenableBuilder(
      valueListenable: loaded,
      builder: (_, ready, _) => ready ? TesseraApp(model: model) : const SizedBox(),
    ),
  );
  await model.open(
    shown: () async {
      loaded.value = true;
      await WidgetsBinding.instance.endOfFrame;
    },
  );
}

class TesseraApp extends StatefulWidget {
  const TesseraApp({super.key, required this.model});
  final AppModel model;

  @override
  State<TesseraApp> createState() => _TesseraAppState();
}

class _TesseraAppState extends State<TesseraApp> {
  final _top = Top();
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onHide: widget.model.left, onShow: widget.model.dailyUpdate);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => App(
    model: widget.model,
    child: Builder(
      builder: (context) {
        final s = App.of(context).settings;
        return MaterialApp(
          title: 'Tessera',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [_top], //
          theme: themeFor(s, Brightness.light),
          darkTheme: themeFor(s, Brightness.dark),
          themeMode: switch (s.look) {
            'light' => ThemeMode.light,
            'dark' || 'black' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          themeAnimationDuration: Duration(milliseconds: s.motion ? 360 : 0),
          home: Shell(top: _top),
        );
      },
    ),
  );
}
