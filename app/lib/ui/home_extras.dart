import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/android_core.dart';
import '../core/custom_configs.dart';
import '../l10n/app_localizations.dart';
import 'brand.dart';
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

/// The phone's home while My configs carry the traffic: the shield, the
/// state, the time and the speed, and the chosen config.
class CustomHome extends StatefulWidget {
  const CustomHome({super.key, required this.vpn, this.onOpenConfigs});

  final VpnStatus vpn;
  final VoidCallback? onOpenConfigs;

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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vpn = widget.vpn;
    final state = vpn.blocked
        ? ShieldState.error
        : vpn.connected
        ? ShieldState.connected
        : (vpn.on || _pending || _choosing)
        ? ShieldState.connecting
        : ShieldState.off;
    final label = switch (state) {
      ShieldState.connected => l.stateConnected,
      ShieldState.connecting => l.stateConnecting,
      ShieldState.error => l.stateBlocked,
      ShieldState.off => l.stateOff,
    };
    final hint = vpn.blocked
        ? l.blockedHint
        : _choosing
        ? l.configsChoosingFastest
        : !vpn.on && vpn.customError.isNotEmpty
        ? vpn.customError
        : vpn.on
        ? (Platform.isAndroid && AndroidCore.isTv
              ? l.tapToDisconnectTv
              : l.tapToDisconnectPhone)
        : (Platform.isAndroid && AndroidCore.isTv
              ? l.tapToConnectTv
              : l.tapToConnectPhone);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final chosen = _store.selected;
        return LayoutBuilder(
          builder: (context, box) {
            final short = box.maxHeight < 700;
            final width = box.maxWidth;
            final side = math.max(20.0, (width - 560) / 2);
            final top = MediaQuery.paddingOf(context).top;
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, top + 14, side, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const AppLogo(size: 30),
                          const SizedBox(width: 10),
                          Brand.goldShader(
                            Text(
                              l.appTitle,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Brand.line),
                            ),
                            child: Text(
                              l.engineCustom,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Brand.gold,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: short ? 8 : 28),
                      Center(
                        child: ShieldButton(
                          size: short ? 150 : 200,
                          state: state,
                          enabled: !_pending,
                          autofocus: Platform.isAndroid && AndroidCore.isTv,
                          tooltip: hint,
                          onPressed: () => unawaited(_toggle()),
                        ),
                      ),
                      SizedBox(height: short ? 6 : 14),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: switch (state) {
                            ShieldState.connected => Brand.goldLight,
                            ShieldState.connecting => Brand.busy,
                            ShieldState.error => Brand.error,
                            ShieldState.off => Brand.text,
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        hint,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Brand.muted,
                        ),
                      ),
                      if (vpn.on && vpn.customProxy.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${l.modeProxyOnly} ${ltr(vpn.customProxy)}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: Brand.gold,
                            ),
                          ),
                        ),
                      SizedBox(height: short ? 12 : 22),
                      if (vpn.on) HomeLiveStats(vpn: vpn),
                      SizedBox(height: short ? 12 : 18),
                      GoldCard(
                        highlighted: vpn.connected,
                        onTap: widget.onOpenConfigs,
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: Brand.goldGradient,
                                boxShadow: [
                                  BoxShadow(
                                    color: Brand.gold.withValues(alpha: 0.35),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Icon(
                                _store.autoFastest
                                    ? Icons.bolt_rounded
                                    : Icons.vpn_key_rounded,
                                color: Brand.black,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _store.autoFastest
                                        ? l.configsAutoFastest
                                        : (chosen?.typeLabel ?? l.engineCustom),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: Brand.gold,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    chosen?.name ?? l.configsChoose,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: Brand.text,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            if (chosen?.ms != null && chosen!.ms! > 0)
                              Text(
                                l.milliseconds(chosen.ms!),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: delayColor(chosen.ms!),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                      if (vpn.on && (vpn.totalDown > 0 || vpn.totalUp > 0))
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            '${l.sessionTraffic}  ↓ ${ltr(formatBytes(vpn.totalDown))}   ↑ ${ltr(formatBytes(vpn.totalUp))}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Brand.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
