import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/android_core.dart';
import '../l10n/app_localizations.dart';
import 'brand.dart';

/// The kill switch, and the way to Android's own Always-on VPN with Block
/// connections without VPN, which is what holds the traffic even while the
/// app is not running.
class ProtectionPage extends StatelessWidget {
  const ProtectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.4,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: AndroidCore.killSwitch,
          builder: (context, on, _) => GoldCard(
            highlighted: on,
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              value: on,
              onChanged: (v) => unawaited(AndroidCore.setKillSwitch(v)),
              secondary: const Icon(Icons.gpp_good_outlined),
              title: Text(
                l.killSwitch,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(l.killSwitchHint),
            ),
          ),
        ),
        const SizedBox(height: 16),
        GoldCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.shield_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l.alwaysOnTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l.alwaysOnHint, style: muted),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  final opened = await AndroidCore.openVpnSettings();
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l.vpnSettingsUnavailable)),
                    );
                  }
                },
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(l.openVpnSettings),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
