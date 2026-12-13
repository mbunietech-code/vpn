import 'package:flutter/material.dart';

import '../api.dart';
import 'customers.dart';
import 'devices.dart';
import 'home.dart';
import 'payments.dart';
import '../i18n.dart';

class Shell extends StatefulWidget {
  const Shell({super.key, required this.api, required this.onSignedOut});
  final Api api;
  final VoidCallback onSignedOut;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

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
