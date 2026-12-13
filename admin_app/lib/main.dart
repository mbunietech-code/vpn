import 'package:flutter/material.dart';

import 'api.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  }

  /// Signed in or out: drop every open page and show the right home.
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
        home: widget.api.signedIn
            ? Shell(api: widget.api, onSignedOut: _changed)
            : LoginScreen(api: widget.api, onSignedIn: _changed),
      );
}
