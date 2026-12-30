import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/app_text.dart';
import '../services/mvpn_scope.dart';
import '../widgets/common.dart';

/// Google Play's "prominent disclosure" for VpnService: shown once, before
/// sign-in and before any data leaves the phone. Only a tap on "Agree" goes on.
class DisclosureScreen extends StatelessWidget {
  const DisclosureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;

    Widget section(String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tt(title), style: theme.titleMedium),
          const SizedBox(height: 6),
          Text(context.tt(body), style: theme.bodyMedium),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                    children: [
                      const Center(child: BrandMark(size: 56)),
                      const SizedBox(height: 16),
                      Text(
                        context.tt('disclosure.title'),
                        textAlign: TextAlign.center,
                        style: theme.titleLarge,
                      ),
                      const SizedBox(height: 24),
                      section('disclosure.vpnTitle', 'disclosure.vpnBody'),
                      section('disclosure.dataTitle', 'disclosure.dataBody'),
                      section('disclosure.useTitle', 'disclosure.useBody'),
                      TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse('${MvpnConfig.apiBase}/legal/privacy'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text(context.tt('disclosure.privacy')),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton(
                        onPressed: MvpnScope.of(context).acceptDisclosure,
                        child: Text(context.tt('disclosure.agree')),
                      ),
                      TextButton(
                        onPressed: SystemNavigator.pop,
                        child: Text(context.tt('disclosure.decline')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
