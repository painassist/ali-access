import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/android_core.dart';
import '../core/custom_configs.dart';
import '../l10n/app_localizations.dart';
import 'brand.dart';
import 'format.dart';
import 'widgets.dart';

/// My configs, as v2rayNG and Hiddify have them: share links pasted, scanned
/// from a QR code or read from a subscription, grouped by subscription, each
/// with its delay and a star; the chosen one carries the VPN when "My
/// configs" is on. The engine switch at the top picks Mozilla's servers or
/// these.
class ConfigsPage extends StatefulWidget {
  const ConfigsPage({super.key});

  @override
  State<ConfigsPage> createState() => _ConfigsPageState();
}

class _ConfigsPageState extends State<ConfigsPage> {
  final _store = ConfigStore.instance;
  bool _favoritesOnly = false;
  String _query = '';
  bool _switching = false;

  /// Subscriptions folded shut, by id.
  final Set<String> _folded = {};

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reportImport(AppLocalizations l, ImportResult r) {
    if (r.added == 0 && r.failed == 0) {
      _notify(l.configsNothingFound);
    } else if (r.failed == 0) {
      _notify(l.configsAdded(r.added));
    } else {
      _notify('${l.configsAdded(r.added)} · ${l.configsFailed(r.failed)}');
    }
  }

  Future<void> _importText(String? text) async {
    final l = AppLocalizations.of(context);
    if (text == null || text.trim().isEmpty) {
      _notify(l.configsNothingFound);
      return;
    }
    // A subscription's address on its own: added as a subscription.
    final trimmed = text.trim();
    if (!trimmed.contains('\n') &&
        (trimmed.startsWith('https://') || trimmed.startsWith('http://'))) {
      await _addSubscription(url: trimmed);
      return;
    }
    try {
      _reportImport(l, await _store.importText(text));
    } on Object catch (e) {
      _notify('$e');
    }
  }

  Future<void> _pasteClipboard() async {
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      if (mounted) {
        _notify(AppLocalizations.of(context).appClipboardUnavailable);
      }
      return;
    }
    await _importText(text);
  }

  Future<void> _scanQr() async {
    final l = AppLocalizations.of(context);
    try {
      final text = await AndroidCore.scanQr();
      if (text != null) await _importText(text);
    } on PlatformException {
      _notify(l.configsCameraUnavailable);
    }
  }

  Future<void> _qrFromImage() async {
    final l = AppLocalizations.of(context);
    final bytes = await AndroidCore.openFile(mimes: const ['image/*']);
    if (bytes == null) return;
    final text = await AndroidCore.decodeQr(bytes);
    if (text == null) {
      _notify(l.configsNoQr);
      return;
    }
    await _importText(text);
  }

  Future<void> _typeLinks() async {
    final l = AppLocalizations.of(context);
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.configsAddManually),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: 'vless://…  vmess://…  trojan://…  ss://…  hy2://…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(l.configsAdd),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text != null) await _importText(text);
  }

  Future<void> _addSubscription({String url = ''}) async {
    final l = AppLocalizations.of(context);
    final result = await _subscriptionDialog(context, url: url);
    if (result == null) return;
    try {
      final r = await _store.addSubscription(
        result.url,
        name: result.name,
        autoUpdateHours: result.hours,
      );
      _reportImport(l, r);
    } on Object catch (e) {
      _notify(l.configsSubscriptionFailed('$e'));
    }
  }

  Future<void> _editSubscription(ConfigSubscription sub) async {
    final result = await _subscriptionDialog(
      context,
      url: sub.url,
      name: sub.name,
      hours: sub.autoUpdateHours,
    );
    if (result == null) return;
    _store.editSubscription(
      sub,
      name: result.name,
      url: result.url,
      autoUpdateHours: result.hours,
    );
  }

  Future<void> _updateSubscription(ConfigSubscription sub) async {
    final l = AppLocalizations.of(context);
    try {
      _reportImport(l, await _store.updateSubscription(sub));
    } on Object catch (e) {
      _notify(l.configsSubscriptionFailed('$e'));
    }
  }

  Future<void> _deleteSubscription(ConfigSubscription sub) async {
    final l = AppLocalizations.of(context);
    final ok = await _confirm(l.configsDeleteSubscriptionConfirm(sub.name));
    if (ok) _store.removeSubscription(sub);
  }

  Future<bool> _confirm(String text) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(text),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l.remove),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _editProfile(ConfigProfile p) async {
    final l = AppLocalizations.of(context);
    final name = TextEditingController(text: p.name);
    final link = TextEditingController(text: p.link);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.configsEdit),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: l.configsName),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: link,
                minLines: 2,
                maxLines: 6,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l.configsLink),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _store.update(p, name: name.text, link: link.text);
      } on Object catch (e) {
        _notify('$e');
      }
    }
    name.dispose();
    link.dispose();
  }

  Future<void> _copyLink(ConfigProfile p) async {
    final l = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: p.shareLink));
    _notify(l.configsLinkCopied);
  }

  Future<void> _setEngine(String value) async {
    if (_switching || value == AndroidCore.engine.value) return;
    setState(() => _switching = true);
    try {
      final status = await AndroidCore.vpnStatus();
      await AndroidCore.setEngine(value, wasOn: status.on);
    } on Object catch (e) {
      _notify('$e');
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _testAll(String mode) async {
    final l = AppLocalizations.of(context);
    await _store.test(null, mode);
    if (_store.autoFastest) {
      final best = _store.selected;
      if (best != null && (best.ms ?? 0) > 0) {
        _notify('${l.configsAutoFastest}: ${best.name}');
      }
    }
  }

  void _showAddSheet() {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, label, action) in [
              (Icons.content_paste_rounded, l.configsPaste, _pasteClipboard),
              // The camera and the QR reader are the phone's.
              if (Platform.isAndroid) ...[
                (Icons.qr_code_scanner_rounded, l.configsScanQr, _scanQr),
                (Icons.image_outlined, l.configsQrImage, _qrFromImage),
              ],
              (
                Icons.rss_feed_rounded,
                l.configsAddSubscription,
                _addSubscription,
              ),
              (Icons.edit_note_rounded, l.configsAddManually, _typeLinks),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(action());
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_store, AndroidCore.engine]),
      builder: (context, _) {
        final custom = AndroidCore.engine.value == 'custom';
        final q = foldForSearch(_query);
        bool shown(ConfigProfile p) =>
            (!_favoritesOnly || p.favorite) &&
            (q.isEmpty ||
                foldForSearch(p.name).contains(q) ||
                foldForSearch(p.server).contains(q) ||
                p.type.contains(q));
        final manual = [
          for (final p in _store.profiles)
            if (p.subscriptionId.isEmpty && shown(p)) p,
        ];
        final children = <Widget>[
          // What carries the traffic.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'mozilla',
                  icon: const Icon(Icons.public_rounded),
                  label: Text(l.engineMozilla),
                ),
                ButtonSegment(
                  value: 'custom',
                  icon: const Icon(Icons.hub_outlined),
                  label: Text(l.engineCustom),
                ),
              ],
              selected: {AndroidCore.engine.value},
              onSelectionChanged: _switching
                  ? null
                  : (v) => unawaited(_setEngine(v.first)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              custom ? l.engineCustomHint : l.engineMozillaHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _showAddSheet,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l.configsAdd),
                ),
                MenuAnchor(
                  builder: (context, menu, _) => OutlinedButton.icon(
                    onPressed: _store.profiles.isEmpty || _store.testingAll
                        ? null
                        : () => menu.isOpen ? menu.close() : menu.open(),
                    icon: _store.testingAll
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.speed_rounded),
                    label: Text(l.configsTestAll),
                  ),
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => unawaited(_testAll('url')),
                      child: Text(l.configsRealDelay),
                    ),
                    MenuItemButton(
                      onPressed: () => unawaited(_testAll('tcp')),
                      child: Text(l.configsTcpPing),
                    ),
                  ],
                ),
                if (_store.subscriptions.isNotEmpty)
                  IconButton(
                    tooltip: l.configsUpdateAll,
                    onPressed: () => unawaited(_store.updateAll()),
                    icon: const Icon(Icons.sync_rounded),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _store.autoFastest,
            onChanged: _store.setAutoFastest,
            secondary: const Icon(Icons.bolt_rounded),
            title: Text(l.configsAutoFastest),
            subtitle: Text(l.configsAutoFastestHint),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l.configsAll),
                  selected: !_favoritesOnly,
                  onSelected: (_) => setState(() => _favoritesOnly = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.star_rounded, size: 18),
                  label: Text(l.favorites),
                  selected: _favoritesOnly,
                  onSelected: (_) => setState(() => _favoritesOnly = true),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: l.search,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ];
        if (_store.profiles.isEmpty && _store.subscriptions.isEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                children: [
                  Brand.goldShader(const Icon(Icons.vpn_key_rounded, size: 56)),
                  const SizedBox(height: 16),
                  Text(
                    l.configsEmpty,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (manual.isNotEmpty) {
          children.add(
            _GroupHeader(title: l.configsManual, count: manual.length),
          );
          children.addAll(manual.map(_tile));
        }
        for (final sub in _store.subscriptions) {
          final list = [
            for (final p in _store.profiles)
              if (p.subscriptionId == sub.id && shown(p)) p,
          ];
          final folded = _folded.contains(sub.id);
          children.add(
            _SubscriptionHeader(
              sub: sub,
              count: list.length,
              folded: folded,
              onFold: () => setState(
                () => folded ? _folded.remove(sub.id) : _folded.add(sub.id),
              ),
              onUpdate: () => unawaited(_updateSubscription(sub)),
              onEdit: () => unawaited(_editSubscription(sub)),
              onDelete: () => unawaited(_deleteSubscription(sub)),
              onTest: () => unawaited(_store.test(list)),
            ),
          );
          if (!folded) children.addAll(list.map(_tile));
        }
        children.add(const SizedBox(height: 32));
        return ListView(children: children);
      },
    );
  }

  Widget _tile(ConfigProfile p) => _ProfileTile(
    profile: p,
    selected: p.id == _store.selectedId,
    onTap: () => unawaited(_store.select(p)),
    onStar: () => _store.toggleFavorite(p),
    onTest: () => unawaited(_store.test([p])),
    onCopy: () => unawaited(_copyLink(p)),
    onEdit: () => unawaited(_editProfile(p)),
    onDelete: () async {
      final l = AppLocalizations.of(context);
      if (await _confirm(l.configsDeleteConfirm(p.name))) {
        await _store.remove(p);
      }
    },
  );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Row(
        children: [
          Brand.goldShader(
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: GoldDivider(height: 12)),
        ],
      ),
    );
  }
}

class _SubscriptionHeader extends StatelessWidget {
  const _SubscriptionHeader({
    required this.sub,
    required this.count,
    required this.folded,
    required this.onFold,
    required this.onUpdate,
    required this.onEdit,
    required this.onDelete,
    required this.onTest,
  });

  final ConfigSubscription sub;
  final int count;
  final bool folded;
  final VoidCallback onFold;
  final VoidCallback onUpdate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final details = [
      if (sub.total > 0)
        l.configsUsage(
          formatBytes(sub.upload + sub.download),
          formatBytes(sub.total),
        ),
      if (sub.expire != null) l.configsExpires(formatDate(l, sub.expire!)),
      if (sub.updatedAt != null) l.configsUpdated(formatAgo(l, sub.updatedAt!)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: GoldCard(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
        onTap: onFold,
        child: Row(
          children: [
            Icon(
              folded ? Icons.chevron_right_rounded : Icons.expand_more_rounded,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${sub.name}  ·  $count',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Brand.goldLight,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (details.isNotEmpty)
                    Text(details.join('  ·  '), style: muted),
                  if (sub.lastError.isNotEmpty)
                    Text(
                      sub.lastError,
                      style: muted?.copyWith(color: theme.colorScheme.error),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (sub.updating)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconButton(
                tooltip: l.configsUpdate,
                onPressed: onUpdate,
                icon: const Icon(Icons.sync_rounded),
              ),
            PopupMenuButton<void>(
              itemBuilder: (context) => [
                PopupMenuItem<void>(onTap: onTest, child: Text(l.configsTest)),
                PopupMenuItem<void>(
                  onTap: onEdit,
                  child: Text(l.configsEditSubscription),
                ),
                PopupMenuItem<void>(onTap: onDelete, child: Text(l.remove)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.selected,
    required this.onTap,
    required this.onStar,
    required this.onTest,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  final ConfigProfile profile;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onStar;
  final VoidCallback onTest;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final p = profile;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: GoldCard(
        highlighted: selected,
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 0, 6),
        onTap: onTap,
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: selected ? Brand.goldGradient : null,
                border: Border.all(
                  color: selected ? Brand.goldLight : Brand.line,
                  width: 1.5,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Brand.gold.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Brand.goldLight : Brand.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Brand.line),
                        ),
                        child: Text(
                          p.typeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Brand.gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          ltr('${p.server}:${p.port}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _DelayChip(profile: p),
            IconButton(
              tooltip: l.favorites,
              onPressed: onStar,
              icon: Icon(
                p.favorite ? Icons.star_rounded : Icons.star_border_rounded,
                color: p.favorite ? Brand.goldLight : Brand.muted,
              ),
            ),
            PopupMenuButton<void>(
              itemBuilder: (context) => [
                PopupMenuItem<void>(onTap: onTest, child: Text(l.configsTest)),
                PopupMenuItem<void>(
                  onTap: onCopy,
                  child: Text(l.configsCopyLink),
                ),
                PopupMenuItem<void>(onTap: onEdit, child: Text(l.configsEdit)),
                PopupMenuItem<void>(onTap: onDelete, child: Text(l.remove)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DelayChip extends StatelessWidget {
  const _DelayChip({required this.profile});

  final ConfigProfile profile;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (profile.testing) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8),
        child: SizedBox.square(
          dimension: 14,
          child: CircularProgressIndicator(strokeWidth: 1.6),
        ),
      );
    }
    final ms = profile.ms;
    if (ms == null) return const SizedBox.shrink();
    final ok = ms > 0;
    return Tooltip(
      message: profile.error,
      child: Text(
        ok ? l.milliseconds(ms) : l.testFailed,
        style: theme.textTheme.labelMedium?.copyWith(
          color: ok ? delayColor(ms) : theme.colorScheme.error,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// What the subscription dialog returns.
typedef _SubscriptionInput = ({String url, String name, int hours});

Future<_SubscriptionInput?> _subscriptionDialog(
  BuildContext context, {
  String url = '',
  String name = '',
  int hours = 24,
}) {
  final l = AppLocalizations.of(context);
  final urlController = TextEditingController(text: url);
  final nameController = TextEditingController(text: name);
  var every = hours;
  return showDialog<_SubscriptionInput>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(l.configsAddSubscription),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: urlController,
                autofocus: url.isEmpty,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: l.configsSubscriptionUrl,
                  hintText: 'https://…',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: InputDecoration(labelText: l.configsName),
              ),
              const SizedBox(height: 16),
              Text(l.configsAutoUpdate),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final h in const [0, 6, 12, 24, 72])
                    ChoiceChip(
                      label: Text(
                        h == 0
                            ? l.configsAutoUpdateOff
                            : l.configsEveryHours(h),
                      ),
                      selected: every == h,
                      onSelected: (_) => setState(() => every = h),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop((
              url: urlController.text.trim(),
              name: nameController.text.trim(),
              hours: every,
            )),
            child: Text(l.save),
          ),
        ],
      ),
    ),
  );
}
