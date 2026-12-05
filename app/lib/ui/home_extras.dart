import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/android_core.dart';
import '../core/custom_configs.dart';
import '../l10n/app_localizations.dart';
import 'brand.dart';
import 'clay.dart';
import 'format.dart';
import 'shield_button.dart';
import 'widgets.dart';

/// Builds with the VPN service's state, read every second while it shows
/// (Android only; elsewhere it stays empty).
class VpnStatusBuilder extends StatefulWidget {
  const VpnStatusBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, VpnStatus vpn) builder;

  @override
  State<VpnStatusBuilder> createState() => _VpnStatusBuilderState();
}

class _VpnStatusBuilderState extends State<VpnStatusBuilder> {
  VpnStatus _vpn = const VpnStatus();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    unawaited(_read());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
  }

  Future<void> _read() async {
    try {
      final vpn = await AndroidCore.vpnStatus();
      if (mounted) setState(() => _vpn = vpn);
    } on Object {
      // The service is starting: the next read.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _vpn);
}

/// h:mm:ss (or m:ss) since [since].
String formatElapsed(DateTime since) {
  final d = DateTime.now().difference(since);
  if (d.isNegative) return '0:00';
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// The connection's time and its live speed, under the shield.
class HomeLiveStats extends StatelessWidget {
  const HomeLiveStats({super.key, required this.vpn});

  final VpnStatus vpn;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final since = vpn.connectedSince ?? vpn.onSince;
    Widget meter(IconData icon, String label, int rate, Color color) =>
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Brand.muted,
                    ),
                  ),
                  Text(
                    ltr(formatRate(rate)),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Brand.text,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (since != null && vpn.connected)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              ltr(formatElapsed(since)),
              style: theme.textTheme.titleMedium?.copyWith(
                color: Brand.goldLight,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: Brand.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Brand.line),
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                meter(
                  Icons.south_rounded,
                  l.download,
                  vpn.down,
                  Brand.goldLight,
                ),
                VerticalDivider(color: Brand.line, width: 1),
                meter(Icons.north_rounded, l.uploadLabel, vpn.up, Brand.gold),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The home screen's labels in the app's language.
ClayLabels clayLabels(AppLocalizations l) => ClayLabels(
  menu: l.homeMenu,
  notifications: l.notificationsTitle,
  servers: l.navServers,
  autoConnect: l.homeAutoConnect,
  splitTunneling: l.splitTunneling,
  settings: l.navSettings,
  download: l.download,
  upload: l.uploadLabel,
  ping: l.homePing,
);

/// The phone's home while My configs carry the traffic: the claymation
/// home with the power button, the live speed, and the chosen config.
class CustomHome extends StatefulWidget {
  const CustomHome({
    super.key,
    required this.vpn,
    this.onOpenConfigs,
    this.chrome = const ClayChrome(),
    this.extras = const [],
  });

  final VpnStatus vpn;
  final VoidCallback? onOpenConfigs;
  final ClayChrome chrome;

  /// Notices under the tiles.
  final List<Widget> extras;

  @override
  State<CustomHome> createState() => _CustomHomeState();
}

class _CustomHomeState extends State<CustomHome> {
  final _store = ConfigStore.instance;

  /// Pressed: until the service reports the change.
  bool _pending = false;

  /// Testing all before connecting to the fastest.
  bool _choosing = false;

  void _notify(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggle() async {
    final l = AppLocalizations.of(context);
    final on = widget.vpn.on;
    if (!on && _store.profiles.isEmpty) {
      widget.onOpenConfigs?.call();
      return;
    }
    setState(() => _pending = true);
    try {
      if (!on && _store.autoFastest) {
        setState(() => _choosing = true);
        final found = await _store.chooseFastest();
        if (mounted) setState(() => _choosing = false);
        if (!found) {
          _notify(l.configsNoneAnswered);
          return;
        }
      } else if (!on && _store.selected == null) {
        await _store.select(_store.profiles.first);
      }
      await AndroidCore.setOn(!on);
    } on VpnNotAllowed {
      // The user said no to the VPN.
    } on PlatformException catch (e) {
      _notify(e.message ?? e.code);
    } on Object catch (e) {
      _notify('$e');
    } finally {
      if (mounted) {
        setState(() {
          _pending = false;
          _choosing = false;
        });
      }
    }
  }

  Future<void> _testChosen() async {
    final chosen = _store.selected;
    if (chosen == null || chosen.testing) return;
    await _store.test([chosen]);
  }

  void _toggleAuto() {
    final l = AppLocalizations.of(context);
    final on = !_store.autoFastest;
    _store.setAutoFastest(on);
    _notify(on ? l.homeAutoConnectOn : l.homeAutoConnectOff);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final vpn = widget.vpn;
    final state = vpn.blocked
        ? ShieldState.error
        : vpn.connected
        ? ShieldState.connected
        : (vpn.on || _pending || _choosing)
        ? ShieldState.connecting
        : ShieldState.off;
    final label = switch (state) {
      ShieldState.connected => l.homeVpnConnected,
      ShieldState.connecting =>
        _choosing ? l.configsChoosingFastest : l.stateConnecting,
      ShieldState.error => l.stateBlocked,
      ShieldState.off => l.stateOff,
    };
    final tv = Platform.isAndroid && AndroidCore.isTv;
    final press = vpn.on
        ? (tv ? l.tapToDisconnectTv : l.tapToDisconnectPhone)
        : (tv ? l.tapToConnectTv : l.tapToConnectPhone);
    final hint = vpn.blocked
        ? l.blockedHint
        : _choosing
        ? l.configsChoosingFastest
        : !vpn.on && vpn.customError.isNotEmpty
        ? vpn.customError
        : press;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final chosen = _store.selected;
        final code = chosen == null ? '' : countryCodeFromName(chosen.name);
        final name = chosen == null ? '' : withoutFlags(chosen.name);
        final title = chosen == null
            ? (_store.autoFastest ? l.configsAutoFastest : l.configsChoose)
            : code.isNotEmpty
            ? countryName(l, code)
            : name;
        final subtitle = chosen == null
            ? (_store.profiles.isEmpty ? '' : l.navConfigs)
            : code.isNotEmpty
            ? '$name · ${chosen.typeLabel}'
            : '${chosen.typeLabel} · ${chosen.server}';
        final ms = chosen?.ms != null && chosen!.ms! > 0 ? chosen.ms : null;
        final since = vpn.connectedSince ?? vpn.onSince;
        Widget note(String text, {Color color = Clay.creamMuted}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: color),
          ),
        );
        return ClayHomeLayout(
          autofocus: tv,
          labels: clayLabels(l),
          chrome: ClayChrome(
            onMenu: widget.chrome.onMenu,
            onBell: widget.chrome.onBell,
            bellDot: widget.chrome.bellDot,
            onServers: widget.chrome.onServers ?? widget.onOpenConfigs,
            onSplit: widget.chrome.onSplit,
            onSettings: widget.chrome.onSettings,
          ),
          data: ClayHomeData(
            state: state,
            statusText: label,
            powerTooltip: press,
            powerEnabled: !_pending,
            onPower: () => unawaited(_toggle()),
            onStatus: () => _notify(hint),
            down: vpn.on ? vpn.down : 0,
            up: vpn.on ? vpn.up : 0,
            pingMs: ms,
            pinging: chosen?.testing ?? false,
            onPing: chosen == null ? null : () => unawaited(_testChosen()),
            flag: code,
            serverTitle: title,
            serverSubtitle: subtitle,
            serverMs: ms,
            onServer: widget.onOpenConfigs,
            autoOn: _store.autoFastest,
            onAuto: _toggleAuto,
            extras: [
              ...widget.extras,
              if (vpn.blocked || (!vpn.on && vpn.customError.isNotEmpty))
                note(hint, color: Clay.red),
              if (since != null && vpn.connected)
                note(
                  ltr(formatElapsed(since)),
                  color: Clay.goldLight,
                ),
              if (vpn.on && vpn.customProxy.isNotEmpty)
                note('${l.modeProxyOnly} ${ltr(vpn.customProxy)}'),
              if (vpn.on && (vpn.totalDown > 0 || vpn.totalUp > 0))
                note(
                  '${l.sessionTraffic}  ↓ ${ltr(formatBytes(vpn.totalDown))}   ↑ ${ltr(formatBytes(vpn.totalUp))}',
                ),
            ],
          ),
        );
      },
    );
  }
}
