import 'package:flutter/material.dart';

import '../api.dart';
import '../widgets.dart';
import 'customers.dart';
import 'devices.dart';
import 'home.dart';
import 'payments.dart';
import '../i18n.dart';
import '../notify.dart';
import '../updater.dart';

class Shell extends StatefulWidget {
  const Shell({super.key, required this.api, required this.onSignedOut});
  final Api api;
  final VoidCallback onSignedOut;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _checking = false;

  /// The build already offered in this run; asked once, not on every return.
  static int _offered = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    startNotifications().catchError((Object _) {});
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  /// Notifications for what changed, and a newer version downloaded by itself.
  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      await checkNow(widget.api);
      final update = await downloadUpdate(widget.api);
      if (update != null && mounted && update.build != _offered) {
        _offered = update.build;
        await _offer(update);
      }
    } catch (_) {
      // Offline or an old server: tried again on the next return.
    } finally {
      _checking = false;
    }
  }

  Future<void> _offer(Update update) async {
    final yes = await confirm(context,
        title: t('Toleo jipya ${update.version}', 'New version ${update.version}'),
        body: t('Limeshapakuliwa. Bonyeza Sakinisha, kisha ukubali.',
            'It is downloaded. Press Install, then accept.'),
        action: t('Sakinisha', 'Install'));
    if (!yes || !mounted) return;
    if (!await installUpdate(update)) {
      // The phone's settings are open; offer again when the admin returns.
      _offered = 0;
    }
  }

  void _go(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    // Only the visible tab exists, so it always opens with fresh data.
    final page = switch (_tab) {
      0 => HomeScreen(
          api: widget.api, go: _go, onSignedOut: widget.onSignedOut),
      1 => CustomersScreen(api: widget.api),
      2 => DevicesScreen(api: widget.api),
      _ => PaymentsScreen(api: widget.api),
    };

    return Scaffold(
      body: page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: t('Nyumbani', 'Home')),
          NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: t('Watu', 'People')),
          NavigationDestination(
              icon: Icon(Icons.phonelink_outlined),
              selectedIcon: Icon(Icons.phonelink),
              label: t('Vifaa', 'Devices')),
          NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: t('Malipo', 'Payments')),
        ],
      ),
    );
  }
}
