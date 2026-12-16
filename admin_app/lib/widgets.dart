import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';
import 'i18n.dart';

/// Loads something, shows it, and reloads on pull-down or [ReloadState.reload].
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final List<Widget> Function(BuildContext, T, VoidCallback reload) builder;

  @override
  State<Loader<T>> createState() => ReloadState<T>();
}

class ReloadState<T> extends State<Loader<T>> {
  T? _data;
  String? _error;
  bool _busy = true;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (!mounted) return;
    final turn = ++_turn;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.load();
      // An older, slower answer must not replace a newer one.
      if (mounted && turn == _turn) setState(() => _data = data);
    } catch (e) {
      // Never leave old rows under a new search or filter.
      if (mounted && turn == _turn) {
        setState(() {
          _data = null;
          _error = '$e';
        });
      }
    } finally {
      if (mounted && turn == _turn) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Column(children: [
      SizedBox(
          height: 2,
          child: _busy ? const LinearProgressIndicator() : null),
      Expanded(
        child: RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            children: [
              if (_error != null)
                Empty(Icons.cloud_off_rounded, _error!,
                    action: TextButton(
                        onPressed: reload, child: Text(t('Jaribu tena', 'Try again')))),
              if (data != null) ...widget.builder(context, data, reload),
            ],
          ),
        ),
      ),
    ]);
  }
}

class Empty extends StatelessWidget {
  const Empty(this.icon, this.text, {super.key, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Column(children: [
          Icon(icon, size: 44, color: kMuted),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: kMuted)),
          ?action,
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .15),
            borderRadius: BorderRadius.circular(99)),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

Pill statusPill(String status) => switch (status) {
      'active' => Pill(t('Anatumia', 'Active'), kGood),
      'online' => const Pill('Online', kGood),
      'paid' => Pill(t('Imelipwa', 'Paid'), kGood),
      'pending_review' => Pill(t('Inasubiri', 'Waiting'), kWarn),
      'pending' => Pill(t('Haina proof', 'No proof'), kMuted),
      'expired' => Pill(t('Imeisha', 'Expired'), kWarn),
      'suspended' => Pill(t('Amezuiwa', 'Blocked'), kBad),
      'removed' => Pill(t('Kimeondolewa', 'Removed'), kBad),
      'failed' => Pill(t('Imekataliwa', 'Rejected'), kBad),
      'offline' => Pill('Offline', kMuted),
      _ => Pill(status, kMuted),
    };

class Section extends StatelessWidget {
  const Section(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Text(title.toUpperCase(),
            style: TextStyle(
                color: kMuted,
                fontSize: 12,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800)),
      );
}

class Pages extends StatelessWidget {
  const Pages(
      {super.key, required this.page, required this.meta, required this.onTurn});
  final int page;
  final Map? meta;
  final ValueChanged<int> onTurn;

  @override
  Widget build(BuildContext context) {
    final last = (meta?['last_page'] as num?)?.toInt() ?? 1;
    if (last <= 1) return SizedBox.shrink();
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
          onPressed: page > 1 ? () => onTurn(page - 1) : null,
          icon: Icon(Icons.chevron_left)),
      Text('$page / $last'),
      IconButton(
          onPressed: page < last ? () => onTurn(page + 1) : null,
          icon: Icon(Icons.chevron_right)),
    ]);
  }
}

String who(Map? customer) =>
    (customer?['email'] ?? customer?['phone'] ?? customer?['name'] ?? '—')
        .toString();

String money(Map invoice) {
  final cents = (invoice['amount_cents'] as num?) ?? 0;
  final currency = '${invoice['currency'] ?? ''}'.toUpperCase();
  final value = cents / 100;
  return '$currency ${value == value.roundToDouble() ? value.round() : value.toStringAsFixed(2)}';
}

/// "12 Des 2026, 14:05" in the phone's own time.
String when(Object? iso) {
  final at = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (at == null) return '—';
  final months = english.value
      ? ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
         'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
      : ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun',
         'Jul', 'Ago', 'Sep', 'Okt', 'Nov', 'Des'];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.day} ${months[at.month - 1]} ${at.year}, ${two(at.hour)}:${two(at.minute)}';
}

String ago(Object? iso) {
  final at = DateTime.tryParse('${iso ?? ''}');
  if (at == null) return t('hajawahi', 'never');
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 2) return t('sasa hivi', 'just now');
  if (d.inHours < 1) return t('dakika ${d.inMinutes} zilizopita', '${d.inMinutes} min ago');
  if (d.inDays < 1) return t('saa ${d.inHours} zilizopita', '${d.inHours} h ago');
  return t('siku ${d.inDays} zilizopita', '${d.inDays} d ago');
}

Future<bool> confirm(BuildContext context,
    {required String title,
    required String body,
    required String action,
    bool danger = false}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: kPanel,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('Ghairi', 'Cancel'))),
        FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: kBad, foregroundColor: kInk)
                : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(action)),
      ],
    ),
  );
  return yes ?? false;
}

/// Runs a change behind a blocking spinner (no double taps) and reports it.
Future<void> run(BuildContext context, Future<void> Function() change,
    String done) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final spinner = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
          canPop: false, child: Center(child: CircularProgressIndicator())));
  navigator.push(spinner);
  var ok = false;
  var message = done;
  try {
    await change();
    ok = true;
  } on ApiError catch (e) {
    message = e.message;
  } catch (e) {
    message = '$e';
  }
  // Gone already if the sign-in ended meanwhile.
  if (spinner.isActive) navigator.removeRoute(spinner);
  messenger.showSnackBar(SnackBar(
      backgroundColor: ok ? kGood : kBad,
      content: Text(message, style: const TextStyle(color: kInk))));
}
