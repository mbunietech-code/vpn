import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/app_text.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../services/mvpn_scope.dart';
import '../theme/mvpn_theme.dart';
import '../widgets/common.dart';

// ============================ AUTH ====================================

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with WidgetsBindingObserver {
  // "Sign in with MbunieHub" stays hidden until EduHub's browser (PKCE)
  // login is live on the VPN side.
  static const _hubLoginEnabled = false;

  final _id = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _vipCode = TextEditingController();
  bool _vip = MvpnConfig.vip; // "I have a VIP code" (event pass, no account)
  bool _sent = false;
  bool _hub = false; // "Sign in with MbunieHub" (email + password)
  bool _busy = false;
  String? _error;
  String? _debugHint;
  Timer? _clipboardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Downloaded from a VIP pass page: its code is on the clipboard. Android
    // only lets a focused app read it, so wait a moment after start.
    _clipboardTimer =
        Timer(const Duration(milliseconds: 600), _checkClipboard);
  }

  @override
  void dispose() {
    _clipboardTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    if (!mounted || _busy) return;
    final state = MvpnScope.read(context);
    if (state.vipBusy) return;
    final code = await state.vipCodeFromClipboard();
    if (code == null || !mounted || _busy) return;
    setState(() {
      _vip = true;
      _hub = false;
      _sent = false;
      _vipCode.text = code;
    });
    await _vipSignIn();
  }

  Future<void> _vipSignIn() => _run(() async {
        final state = MvpnScope.read(context);
        await state.loginWithVip(_vipCode.text);
        await state.forgetClipboardVip();
      });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Explain a remote sign-out (e.g. an admin removed this device).
    final state = MvpnScope.read(context);
    if (state.signOutNotice != null) {
      _error = state.signOutNotice;
      state.signOutNotice = null;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'auth.netError');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(dynamic state, String code) => _run(() async {
        await state.verifyOtp(code);
        // Close the OS autofill session so its overlay doesn't linger.
        TextInput.finishAutofillContext();
      });

  Future<void> _hubSignIn() => _run(() async {
        await MvpnScope.read(context).loginWithEduHub(_id.text, _password.text);
        TextInput.finishAutofillContext();
      });

  Future<void> _send0() => _run(() async {
        final hint = await MvpnScope.read(context).requestOtpReturningDebug(_id.text);
        setState(() {
          _sent = true;
          _debugHint = hint;
        });
      });

  @override
  Widget build(BuildContext context) {
    final state = MvpnScope.of(context);
    final c = context.mvpn;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  Center(
                    child: const BrandMark(size: 68, shadow: true),
                  ),
                  const SizedBox(height: 20),
                  Text(MvpnConfig.appName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary)),
                  const SizedBox(height: 6),
                  Text(
                    _sent
                        ? context.tr.p('auth.sentTo', _id.text.trim())
                        : context.tr.t(MvpnConfig.vip ? 'vip.tagline' : 'auth.tagline'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13.5, height: 1.4, color: c.textSecondary),
                  ),
                  const SizedBox(height: 30),
                  AutofillGroup(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: state.vipBusy
                          ? _vipLinkBusy(c)
                          : _vip
                          ? _vipStep(c)
                          : _hub
                          ? _hubStep(c)
                          : _sent
                              ? _verifyStep(state, c)
                              : _idStep(c),
                    ),
                  ),
                  if ((_error ?? state.vipError) != null) ...[
                    const SizedBox(height: 16),
                    Text(context.tr.t((_error ?? state.vipError)!),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.danger, fontSize: 13)),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    context.tr.t('auth.legal'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, height: 1.5, color: c.textHint),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _idStep(MvpnColors c) {
    return Column(
      key: const ValueKey('id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _id,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          autofillHints: const [
            AutofillHints.email,
          ],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) =>
              _id.text.trim().isNotEmpty && !_busy ? _send0() : null,
          decoration: const InputDecoration(
            hintText: 'you@email.com',
            prefixIcon: Icon(Icons.alternate_email_rounded),
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton(
          onPressed: _busy || _id.text.trim().isEmpty ? null : _send0,
          child: _busy ? const BtnSpinner() : Text(context.tr.t('auth.sendCode')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _vip = true;
                    _error = null;
                  }),
          icon: const Icon(Icons.confirmation_number_rounded, size: 18),
          label: Text(context.tr.t('auth.vip')),
        ),
        if (_hubLoginEnabled) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _hub = true;
                      _error = null;
                    }),
            icon: const Icon(Icons.school_rounded, size: 18),
            label: Text(context.tr.t('auth.hub')),
          ),
        ],
      ],
    );
  }

  Widget _vipLinkBusy(MvpnColors c) {
    return Column(
      key: const ValueKey('vipLink'),
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Text(context.tr.t('auth.vipBusy'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: c.textSecondary)),
      ],
    );
  }

  Widget _vipStep(MvpnColors c) {
    final ready = _vipCode.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length >= 8;
    return Column(
      key: const ValueKey('vip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr.t('auth.vipHint'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textSecondary)),
        const SizedBox(height: 14),
        TextField(
          controller: _vipCode,
          autofocus: _vipCode.text.isEmpty,
          textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 20,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 4),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- :]')),
            TextInputFormatter.withFunction(
                (_, v) => v.copyWith(text: v.text.toUpperCase())),
          ],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => ready && !_busy ? _vipSignIn() : null,
          decoration: const InputDecoration(counterText: '', hintText: 'XXXX-XXXX'),
        ),
        const SizedBox(height: 14),
        ElevatedButton(
          onPressed: _busy || !ready ? null : _vipSignIn,
          child: _busy ? const BtnSpinner() : Text(context.tr.t('auth.vipSignIn')),
        ),
        if (!MvpnConfig.vip)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _vip = false;
                      _vipCode.clear();
                      _error = null;
                    }),
            child: Text(context.tr.t('auth.useCode')),
          ),
      ],
    );
  }

  Widget _hubStep(MvpnColors c) {
    final ready = _id.text.trim().contains('@') && _password.text.isNotEmpty;
    return Column(
      key: const ValueKey('hub'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr.t('auth.hubHint'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textSecondary)),
        const SizedBox(height: 14),
        TextField(
          controller: _id,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email, AutofillHints.username],
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'you@email.com',
            prefixIcon: Icon(Icons.alternate_email_rounded),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => ready && !_busy ? _hubSignIn() : null,
          decoration: InputDecoration(
            hintText: context.tr.t('auth.password'),
            prefixIcon: const Icon(Icons.lock_rounded),
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton(
          onPressed: _busy || !ready ? null : _hubSignIn,
          child: _busy ? const BtnSpinner() : Text(context.tr.t('auth.hubSignIn')),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _hub = false;
                    _password.clear();
                    _error = null;
                  }),
          child: Text(context.tr.t('auth.useCode')),
        ),
      ],
    );
  }

  Widget _verifyStep(dynamic state, MvpnColors c) {
    return Column(
      key: const ValueKey('code'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          style: const TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 10),
          onChanged: (v) {
            setState(() {});
            if (v.length == 6 && !_busy) {
              _verify(state, v);
            }
          },
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(counterText: '', hintText: '******'),
        ),
        if (_debugHint != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.tr.p('auth.debugCode', _debugHint!),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: c.textHint)),
          ),
        const SizedBox(height: 14),
        ElevatedButton(
          onPressed: _busy || _code.text.length != 6
              ? null
              : () => _verify(state, _code.text),
          child: _busy ? const BtnSpinner() : Text(context.tr.t('auth.verify')),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _sent = false;
                    _code.clear();
                    _error = null;
                  }),
          child: Text(context.tr.t('auth.changeId')),
        ),
      ],
    );
  }
}

// ============================ VIP =====================================

/// VIP app: the pass is over or switched off. Nothing to buy in the app;
/// check again, or enter another code.
class VipEndedScreen extends StatefulWidget {
  const VipEndedScreen({super.key});

  @override
  State<VipEndedScreen> createState() => _VipEndedScreenState();
}

class _VipEndedScreenState extends State<VipEndedScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MvpnScope.read(context).refreshSubscription();
    } catch (_) {
      _error = 'auth.netError';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = MvpnScope.of(context);
    final c = context.mvpn;
    final key = switch (state.subStatus) {
      'expired' => 'vip.ended',
      'suspended' => 'vip.off',
      _ => 'vip.none',
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandMark(size: 68, shadow: true)),
                  const SizedBox(height: 20),
                  Text(context.tr.t(key),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 15, height: 1.5, color: c.textPrimary)),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(context.tr.t(_error!),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.danger, fontSize: 13)),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _busy ? null : _check,
                    child: _busy
                        ? const BtnSpinner()
                        : Text(context.tr.t('vip.checkAgain')),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            await state.vpn.disconnect();
                            await state.logout();
                          },
                    child: Text(context.tr.t('vip.newCode')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================ PLANS ===================================

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  String _currency = 'cny';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = MvpnScope.read(context);
    try {
      await state.loadPlans();
      await state.refreshSubscription();
      if (mounted) {
        setState(() {
          _currency = state.currencies.first;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'plans.loadError';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = MvpnScope.of(context);
    final c = context.mvpn;
    final canPop = Navigator.of(context).canPop();

    if (MvpnConfig.playStore) return _PlanStatus(canPop: canPop);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: canPop,
        title: Text(context.tr.t('plans.title')),
        actions: [
          if (!canPop)
            TextButton(onPressed: state.logout, child: Text(context.tr.t('plans.logout'))),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorBox(text: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    Text(context.tr.t('plans.headline'),
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary)),
                    const SizedBox(height: 4),
                    Text(context.tr.t('plans.sub'),
                        style:
                            TextStyle(fontSize: 13, color: c.textSecondary)),
                    const SizedBox(height: 18),
                    if (state.awaitingPayment)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: InlineNotice(
                          text: context.tr.t('plans.processing'),
                          tone: NoticeTone.warning,
                          action: context.tr.t('common.check'),
                          onAction: state.refreshSubscription,
                        ),
                      ),
                    if (state.currencies.length > 1)
                      Center(
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            for (final cur in state.currencies)
                              ButtonSegment(
                                value: cur,
                                label: Text(switch (cur) {
                                  'cny' => '¥ Yuan',
                                  'tzs' => 'TSh',
                                  _ => '\$ USD',
                                }),
                              ),
                          ],
                          selected: {_currency},
                          onSelectionChanged: (s) =>
                              setState(() => _currency = s.first),
                        ),
                      ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < state.plans.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PlanCard(
                          plan: state.plans[i],
                          currency: _currency,
                          highlight: state.plans.length > 2 &&
                              i == state.plans.length - 2,
                          onChoose: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => CheckoutScreen(
                                plan: state.plans[i],
                                currency: _currency,
                                price: state.plans[i].priceDisplay[_currency] ?? '—',
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        context.tr.t('plans.payFooter'),
                        style: TextStyle(fontSize: 11.5, color: c.textHint),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.currency,
    required this.onChoose,
    this.highlight = false,
  });
  final Plan plan;
  final String currency;
  final VoidCallback onChoose;
  final bool highlight;

  String _perMonth(BuildContext context) {
    final price = plan.priceDisplay[currency] ?? '';
    final n = double.tryParse(price.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (n == null || plan.days < 28) return '';
    final months = plan.days / 30.0;
    final sym = price.replaceAll(RegExp(r'[0-9.,]'), '').trim();
    final v = '$sym${(n / months).toStringAsFixed(n / months >= 10 ? 0 : 2)}';
    return context.tr.p('plans.perMonth', v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mvpn;
    final tr = context.tr;
    final pm = _perMonth(context);
    return MvpnCard(
      onTap: onChoose,
      borderColor: highlight ? c.brand : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(plan.name,
                  style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary)),
              const SizedBox(width: 8),
              if (highlight)
                MvpnBadge(tr.t('plans.popular'),
                    color: c.brand, icon: Icons.star_rounded),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(plan.priceDisplay[currency] ?? '—',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary)),
              const SizedBox(width: 8),
              if (pm.isNotEmpty)
                Text(pm,
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
            ],
          ),
          const SizedBox(height: 14),
          _feature(c, Icons.event_available_rounded, tr.p('plans.days', plan.days)),
          _feature(c, Icons.devices_rounded, tr.p('plans.devices', plan.maxDevices)),
          _feature(c, Icons.all_inclusive_rounded, tr.t('plans.unlimited')),
          _feature(c, Icons.bolt_rounded, tr.t('plans.protocols')),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: onChoose,
            style: highlight
                ? null
                : ElevatedButton.styleFrom(
                    backgroundColor: c.surfaceAlt,
                    foregroundColor: c.textPrimary),
            child: Text(context.tr.t('plans.choose')),
          ),
        ],
      ),
    );
  }

  Widget _feature(MvpnColors c, IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(icon, size: 15, color: c.success),
            const SizedBox(width: 9),
            Text(text, style: TextStyle(fontSize: 13, color: c.textSecondary)),
          ],
        ),
      );
}

// ============================ CHECKOUT (manual v1) ====================

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.plan,
    required this.currency,
    required this.price,
  });

  final Plan plan;
  final String currency;
  final String price;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

enum _Step { pickMethod, pay, waiting }

class _CheckoutScreenState extends State<CheckoutScreen> {
  _Step _step = _Step.pickMethod;
  bool _instant = false;
  PayMethod? _method;
  int? _invoiceId;
  File? _proof;
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _devMode =>
      MvpnConfig.apiBase.contains('localhost') ||
      MvpnConfig.apiBase.contains('10.0.2.2');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMethods());
  }

  Future<void> _loadMethods() async {
    try {
      await MvpnScope.read(context).loadPayMethods();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _createInvoice() async {
    final state = MvpnScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _invoiceId = await state.startManualCheckout(
          widget.plan.code, widget.currency, _method?.id);
      setState(() => _step = _Step.pay);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'checkout.failStart');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickProof() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: false,
    );
    final path = r?.files.single.path;
    if (path != null) setState(() => _proof = File(path));
  }

  Future<void> _submit() async {
    if (_proof == null || _invoiceId == null) return;
    final state = MvpnScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.submitProof(_invoiceId!, _proof!, note: _note.text.trim());
      setState(() => _step = _Step.waiting);
      _poll();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'checkout.failUpload');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _payInstant(String provider, String? forcedCurrency) async {
    final state = MvpnScope.read(context);
    setState(() {
      _busy = true;
      _instant = true;
      _error = null;
    });
    try {
      final url = await state.startCheckout(
          widget.plan.code, provider, forcedCurrency ?? widget.currency);
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      setState(() => _step = _Step.waiting);
      _poll();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'checkout.failStart');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _poll() async {
    final state = MvpnScope.read(context);
    for (var i = 0; i < 200 && mounted && _step == _Step.waiting; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      try {
        await state.refreshSubscription();
        if (state.subStatus == 'active' && mounted) {
          Navigator.of(context).popUntil((r) => r.isFirst);
          state.connectAfterPayment();
          return;
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = MvpnScope.of(context);
    final c = context.mvpn;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr.t('checkout.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          MvpnCard(
            child: Row(
              children: [
                Expanded(
                  child: Text('${widget.plan.name} · ${context.tr.p('plans.days', widget.plan.days)}',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary)),
                ),
                Text(widget.price,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_step == _Step.pickMethod) ..._pickMethodStep(state, c),
          if (_step == _Step.pay) ..._payStep(c),
          if (_step == _Step.waiting) _waitingCard(c),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(context.tr.t(_error!), style: TextStyle(color: c.danger, fontSize: 13)),
          ],
          if (_devMode && _step != _Step.waiting) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () async {
                await state.devCompletePayment();
                if (context.mounted && state.subStatus == 'active') {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
              child: const Text('(dev) complete now'),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _pickMethodStep(dynamic state, MvpnColors c) {
    final methods = state.payMethods as List<PayMethod>;
    final instant =
        (state.instantProviders as List).cast<Map<String, dynamic>>();
    final tr = context.tr;

    return [
      if (instant.isNotEmpty) ...[
        SectionCaption(tr.t('checkout.instant')),
        for (final p in instant)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: _busy
                  ? null
                  : () => _payInstant(
                      p['provider'] as String, p['currency'] as String?),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.brand.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.brand.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.flash_on_rounded, color: c.brand, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p['label'] as String,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary)),
                          Text(tr.t('checkout.instantSub'),
                              style: TextStyle(
                                  fontSize: 12, color: c.textSecondary)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.brand),
                  ],
                ),
              ),
            ),
          ),
        if (methods.isNotEmpty) SectionCaption(tr.t('checkout.manualSection')),
      ],
      if (instant.isEmpty) SectionCaption(tr.t('checkout.pickMethod')),
      if (methods.isEmpty && instant.isEmpty)
        InlineNotice(
          text: tr.t('checkout.noMethods'),
          tone: NoticeTone.warning,
        ),
      for (final m in methods)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _MethodTile(
            method: m,
            selected: _method?.id == m.id,
            onTap: () => setState(() => _method = m),
          ),
        ),
      if (methods.isNotEmpty) ...[
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _busy || _method == null ? null : _createInvoice,
          child: _busy ? const BtnSpinner() : Text(tr.t('common.continue')),
        ),
      ],
    ];
  }

  List<Widget> _payStep(MvpnColors c) {
    final m = _method!;
    return [
      SectionCaption(context.tr.t('checkout.payAmount')),
      MvpnCard(
        child: Column(
          children: [
            Text(context.tr.p('checkout.payWith', m.label),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary)),
            const SizedBox(height: 4),
            Text(widget.price,
                style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: c.brand)),
            if (m.qrUrl != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(m.qrUrl!,
                    height: 220,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            ],
            if (m.accountRef != null) ...[
              const SizedBox(height: 12),
              SelectableText(m.accountRef!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary)),
            ],
            if (m.instructions != null) ...[
              const SizedBox(height: 12),
              Text(m.instructions!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12.5, height: 1.4, color: c.textSecondary)),
            ],
          ],
        ),
      ),
      SectionCaption(context.tr.t('checkout.uploadProof')),
      MvpnCard(
        child: Column(
          children: [
            if (_proof == null)
              OutlinedButton.icon(
                onPressed: _pickProof,
                icon: const Icon(Icons.upload_rounded, size: 18),
                label: Text(context.tr.t('checkout.pickImage')),
              )
            else
              Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(_proof!, height: 160, fit: BoxFit.cover),
                  ),
                  TextButton(
                      onPressed: _pickProof, child: Text(context.tr.t('checkout.changeImage'))),
                ],
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLength: 300,
              decoration: InputDecoration(
                hintText: context.tr.t('checkout.noteHint'),
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      ElevatedButton(
        onPressed: _busy || _proof == null ? null : _submit,
        child: _busy ? const BtnSpinner() : Text(context.tr.t('checkout.submit')),
      ),
    ];
  }

  Widget _waitingCard(MvpnColors c) => MvpnCard(
        child: Column(
          children: [
            Icon(Icons.hourglass_top_rounded, size: 34, color: c.warning),
            const SizedBox(height: 12),
            Text(
                context.tr
                    .t(_instant ? 'checkout.waitingAuto' : 'checkout.waitingTitle'),
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary)),
            const SizedBox(height: 6),
            Text(
              context.tr.t(
                  _instant ? 'checkout.waitingAutoBody' : 'checkout.waitingBody'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 3)),
          ],
        ),
      );
}

class _MethodTile extends StatelessWidget {
  const _MethodTile(
      {required this.method, required this.selected, required this.onTap});
  final PayMethod method;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (method.type) {
        'alipay' => Icons.account_balance_wallet_rounded,
        'wechat' => Icons.chat_rounded,
        'bank' => Icons.account_balance_rounded,
        'crypto' => Icons.currency_bitcoin_rounded,
        _ => Icons.payments_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.mvpn;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? c.brand.withValues(alpha: 0.06) : c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: selected ? c.brand : c.border, width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Icon(_icon, color: selected ? c.brand : c.textSecondary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(method.label,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary)),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? c.brand : c.textHint,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

/// Play Store build stand-in for the plans list: plan status only.
class _PlanStatus extends StatelessWidget {
  const _PlanStatus({required this.canPop});
  final bool canPop;

  @override
  Widget build(BuildContext context) {
    final state = MvpnScope.of(context);
    final c = context.mvpn;
    final tr = context.tr;
    final active = state.subStatus == 'active';

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: canPop,
        title: Text(tr.t('plans.statusTitle')),
        actions: [
          if (!canPop)
            TextButton(onPressed: state.logout, child: Text(tr.t('plans.logout'))),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? Icons.verified_rounded : Icons.workspace_premium_outlined,
                size: 48,
                color: active ? c.success : c.textHint,
              ),
              const SizedBox(height: 14),
              Text(
                active ? tr.t('plans.active') : tr.t('plans.noActive'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary),
              ),
              if (state.identifier != null) ...[
                const SizedBox(height: 6),
                Text(state.identifier!,
                    style: TextStyle(fontSize: 13, color: c.textSecondary)),
              ],
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: state.refreshSubscription,
                child: Text(tr.t('common.check')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.mvpn;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: c.textHint),
            const SizedBox(height: 14),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: c.textSecondary)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: Text(context.tr.t('common.retry'))),
          ],
        ),
      ),
    );
  }
}
