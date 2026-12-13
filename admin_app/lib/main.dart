import 'package:flutter/material.dart';

import 'api.dart';
import 'i18n.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadLanguage();
  final api = Api();
  try {
    await api.restore();
  } catch (_) {
    await api.forget();
  }
  runApp(AdminApp(api: api));
}

class AdminApp extends StatefulWidget {
  const AdminApp({super.key, required this.api});
  final Api api;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.api.onSignedOut = _changed;
    english.addListener(_changed);
  }

  @override
  void dispose() {
    english.removeListener(_changed);
    super.dispose();
  }

  /// Signed in or out, or another language: drop every open page and show the right home.
  void _changed() {
    if (!mounted) return;
    _navigator.currentState?.popUntil((r) => r.isFirst);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mbunie Admin',
        debugShowCheckedModeBanner: false,
        theme: adminTheme(),
        navigatorKey: _navigator,
        // A new key rebuilds every text in the chosen language.
        home: KeyedSubtree(
          key: ValueKey(english.value),
          child: widget.api.signedIn
              ? Shell(api: widget.api, onSignedOut: _changed)
              : LoginScreen(api: widget.api, onSignedIn: _changed),
        ),
      );
}
