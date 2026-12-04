import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'android_core.dart';

/// One of the user's own configs: a share link (vless://, vmess://, …).
class ConfigProfile {
  ConfigProfile({
    required this.id,
    required this.link,
    required this.name,
    required this.type,
    required this.server,
    required this.port,
    this.subscriptionId = '',
    this.favorite = false,
    this.ms,
    this.error = '',
  });

  factory ConfigProfile.fromJson(Map<String, Object?> j) => ConfigProfile(
    id: '${j['id'] ?? ''}',
    link: '${j['link'] ?? ''}',
    name: '${j['name'] ?? ''}',
    type: '${j['type'] ?? ''}',
    server: '${j['server'] ?? ''}',
    port: j['port'] is int ? j['port'] as int : 0,
    subscriptionId: '${j['sub'] ?? ''}',
    favorite: j['fav'] == true,
    ms: j['ms'] is int ? j['ms'] as int : null,
    error: '${j['err'] ?? ''}',
  );

  final String id;
  String link;
  String name;
  String type;
  String server;
  int port;

  /// The subscription it came from; '' for one added by hand.
  String subscriptionId;
  bool favorite;

  /// The last test: its delay, -1 for a failure, null for none yet.
  int? ms;
  String error;

  /// Being tested now.
  bool testing = false;

  Map<String, Object?> toJson() => {
    'id': id,
    'link': link,
    'name': name,
    'type': type,
    'server': server,
    'port': port,
    if (subscriptionId.isNotEmpty) 'sub': subscriptionId,
    if (favorite) 'fav': true,
    if (ms != null) 'ms': ms,
    if (error.isNotEmpty) 'err': error,
  };

  /// The protocol as people know it.
  String get typeLabel => switch (type) {
    'vless' => 'VLESS',
    'vmess' => 'VMess',
    'trojan' => 'Trojan',
    'shadowsocks' => 'Shadowsocks',
    'hysteria2' => 'Hysteria2',
    'hysteria' => 'Hysteria',
    'tuic' => 'TUIC',
    'wireguard' => 'WireGuard',
    'socks' => 'SOCKS',
    _ => type.toUpperCase(),
  };

  /// The link with [name] as its label, to share.
  String get shareLink {
    if (link.startsWith('vmess://') && !link.contains('@')) {
      try {
        var body = link.substring(8);
        final hash = body.indexOf('#');
        if (hash >= 0) body = body.substring(0, hash);
        final json = jsonDecode(
          utf8.decode(base64.decode(base64.normalize(body))),
        ) as Map<String, Object?>;
        json['ps'] = name;
        return 'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';
      } on Object {
        return link;
      }
    }
    final hash = link.indexOf('#');
    final base = hash >= 0 ? link.substring(0, hash) : link;
    return '$base#${Uri.encodeComponent(name)}';
  }
}

/// A subscription: a URL that lists configs, fetched again on demand or
/// every [autoUpdateHours].
class ConfigSubscription {
  ConfigSubscription({
    required this.id,
    required this.name,
    required this.url,
    this.autoUpdateHours = 0,
    this.updatedAt,
    this.upload = 0,
    this.download = 0,
    this.total = 0,
    this.expire,
    this.lastError = '',
  });

  factory ConfigSubscription.fromJson(Map<String, Object?> j) =>
      ConfigSubscription(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        url: '${j['url'] ?? ''}',
        autoUpdateHours: j['auto'] is int ? j['auto'] as int : 0,
        updatedAt: j['updated'] is int
            ? DateTime.fromMillisecondsSinceEpoch(j['updated'] as int)
            : null,
        upload: j['up'] is int ? j['up'] as int : 0,
        download: j['down'] is int ? j['down'] as int : 0,
        total: j['total'] is int ? j['total'] as int : 0,
        expire: j['expire'] is int
            ? DateTime.fromMillisecondsSinceEpoch((j['expire'] as int) * 1000)
            : null,
        lastError: '${j['err'] ?? ''}',
      );

  final String id;
  String name;
  String url;

  /// 0 for never by itself.
  int autoUpdateHours;
  DateTime? updatedAt;

  /// From the provider's subscription-userinfo header, in bytes.
  int upload;
  int download;
  int total;
  DateTime? expire;
  String lastError;

  /// Being fetched now.
  bool updating = false;

  bool get due =>
      autoUpdateHours > 0 &&
      (updatedAt == null ||
          DateTime.now().difference(updatedAt!) >
              Duration(hours: autoUpdateHours));

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    if (autoUpdateHours > 0) 'auto': autoUpdateHours,
    if (updatedAt != null) 'updated': updatedAt!.millisecondsSinceEpoch,
    if (upload > 0) 'up': upload,
    if (download > 0) 'down': download,
    if (total > 0) 'total': total,
    if (expire != null) 'expire': expire!.millisecondsSinceEpoch ~/ 1000,
    if (lastError.isNotEmpty) 'err': lastError,
  };
}

/// What an import found.
class ImportResult {
  const ImportResult(this.added, this.failed);

  final int added;
  final int failed;
}

/// The user's configs and subscriptions, kept in the core's data folder
/// (my-configs.json), and which one the VPN uses.
class ConfigStore extends ChangeNotifier {
  ConfigStore._();

  static final instance = ConfigStore._();

  final List<ConfigProfile> profiles = [];
  final List<ConfigSubscription> subscriptions = [];

  /// The chosen config's id; '' for none.
  String selectedId = '';

  /// Connect to the fastest config (after a test) instead of a chosen one.
  bool autoFastest = false;

  /// Starred Mozilla locations (country codes), for the server list.
  final Set<String> favoriteLocations = {};

  /// A test of all runs.
  bool testingAll = false;

  String _file = '';
  bool _loaded = false;
  Timer? _autoTimer;
  final _random = math.Random();

  ConfigProfile? get selected {
    for (final p in profiles) {
      if (p.id == selectedId) return p;
    }
    return null;
  }

  Future<void> load(String dataDir) async {
    if (_loaded) return;
    _loaded = true;
    _file = '$dataDir${Platform.pathSeparator}my-configs.json';
    try {
      final file = File(_file);
      if (!await file.exists()) return;
      final j = jsonDecode(await file.readAsString()) as Map<String, Object?>;
      for (final p in (j['profiles'] as List<Object?>? ?? const [])) {
        profiles.add(ConfigProfile.fromJson(p! as Map<String, Object?>));
      }
      for (final s in (j['subscriptions'] as List<Object?>? ?? const [])) {
        subscriptions.add(
          ConfigSubscription.fromJson(s! as Map<String, Object?>),
        );
      }
      selectedId = '${j['selected'] ?? ''}';
      autoFastest = j['autoFastest'] == true;
      favoriteLocations.addAll([
        for (final c in (j['favoriteLocations'] as List<Object?>? ?? const []))
          '$c',
      ]);
    } on Object catch (e) {
      debugPrint('my configs: reading failed: $e');
    }
    notifyListeners();
  }

  Future<void> _save() async {
    if (_file.isEmpty) return;
    final text = jsonEncode({
      'profiles': [for (final p in profiles) p.toJson()],
      'subscriptions': [for (final s in subscriptions) s.toJson()],
      'selected': selectedId,
      'autoFastest': autoFastest,
      'favoriteLocations': favoriteLocations.toList()..sort(),
    });
    try {
      final tmp = File('$_file.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(_file);
    } on Object catch (e) {
      debugPrint('my configs: saving failed: $e');
    }
  }

  void _changed() {
    notifyListeners();
    unawaited(_save());
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(1 << 20).toRadixString(36)}';

  List<ConfigProfile> _parse(String json, String subscriptionId) {
    final j = jsonDecode(json) as Map<String, Object?>;
    return [
      for (final p in (j['profiles'] as List<Object?>? ?? const []))
        ConfigProfile.fromJson({
          ...(p! as Map<String, Object?>),
          'id': _newId(),
          'sub': subscriptionId,
        }),
    ];
  }

  int _failed(String json) =>
      ((jsonDecode(json) as Map<String, Object?>)['failed'] as int?) ?? 0;

  /// Adds the links in [text] (pasted, scanned, or read from a QR image).
  Future<ImportResult> importText(String text) async {
    final json = await AndroidCore.customParse(text);
    final found = _parse(json, '');
    final known = {for (final p in profiles) p.link};
    final fresh = [
      for (final p in found)
        if (known.add(p.link)) p,
    ];
    profiles.addAll(fresh);
    if (selectedId.isEmpty && fresh.isNotEmpty) {
      await select(fresh.first);
    }
    _changed();
    return ImportResult(fresh.length, _failed(json));
  }

  /// Adds a subscription and fetches it.
  Future<ImportResult> addSubscription(
    String url, {
    String name = '',
    int autoUpdateHours = 24,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const FormatException('not a URL');
    }
    final sub = ConfigSubscription(
      id: _newId(),
      name: name.trim().isEmpty ? uri.host : name.trim(),
      url: url.trim(),
      autoUpdateHours: autoUpdateHours,
    );
    subscriptions.add(sub);
    _changed();
    return updateSubscription(sub);
  }

  void editSubscription(
    ConfigSubscription sub, {
    required String name,
    required String url,
    required int autoUpdateHours,
  }) {
    sub
      ..name = name.trim().isEmpty ? sub.name : name.trim()
      ..url = url.trim().isEmpty ? sub.url : url.trim()
      ..autoUpdateHours = autoUpdateHours;
    _changed();
  }

  void removeSubscription(ConfigSubscription sub) {
    subscriptions.remove(sub);
    profiles.removeWhere((p) => p.subscriptionId == sub.id);
    _changed();
  }

  /// Fetches [sub] again: its configs replace the old ones (a favorite, a
  /// test and the choice stay with a config whose link is the same).
  Future<ImportResult> updateSubscription(ConfigSubscription sub) async {
    sub
      ..updating = true
      ..lastError = '';
    notifyListeners();
    try {
      final body = await _fetch(sub);
      final json = await AndroidCore.customParse(body);
      final found = _parse(json, sub.id);
      if (found.isEmpty) {
        throw const FormatException('no configs in the subscription');
      }
      final old = {
        for (final p in profiles)
          if (p.subscriptionId == sub.id) p.link: p,
      };
      String? selectedLink;
      final chosen = selected;
      if (chosen != null && chosen.subscriptionId == sub.id) {
        selectedLink = chosen.link;
      }
      final kept = <ConfigProfile>[];
      for (final p in found) {
        final before = old[p.link];
        if (before != null) {
          before
            ..name = p.name
            ..type = p.type
            ..server = p.server
            ..port = p.port;
          kept.add(before);
        } else {
          kept.add(p);
        }
      }
      // In place of the old ones, where they were.
      final at = profiles.indexWhere((p) => p.subscriptionId == sub.id);
      profiles.removeWhere((p) => p.subscriptionId == sub.id);
      profiles.insertAll(at < 0 ? profiles.length : at, kept);
      if (selectedLink != null && !kept.any((p) => p.link == selectedLink)) {
        selectedId = '';
      }
      if (selectedId.isEmpty && kept.isNotEmpty) await select(kept.first);
      sub.updatedAt = DateTime.now();
      return ImportResult(found.length, _failed(json));
    } on Object catch (e) {
      sub.lastError = e is HttpException ? e.message : '$e';
      rethrow;
    } finally {
      sub.updating = false;
      _changed();
    }
  }

  /// The subscription's body: directly, or through the running VPN's
  /// local proxy when the direct way fails (a blocked provider).
  Future<String> _fetch(ConfigSubscription sub) async {
    Object? firstError;
    for (final viaProxy in [false, true]) {
      String proxy = '';
      if (viaProxy) {
        try {
          final s = await AndroidCore.vpnStatus();
          proxy = s.customProxy;
        } on Object {
          proxy = '';
        }
        if (proxy.isEmpty) break;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..userAgent = 'v2rayNG/1.10.0 (Ali Access)';
      if (proxy.isNotEmpty) client.findProxy = (_) => 'PROXY $proxy';
      try {
        final request = await client.getUrl(Uri.parse(sub.url));
        final response = await request.close().timeout(
          const Duration(seconds: 30),
        );
        final body = await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        _readUserInfo(sub, response.headers.value('subscription-userinfo'));
        final title = response.headers.value('profile-title');
        if (title != null &&
            title.isNotEmpty &&
            sub.name == Uri.parse(sub.url).host) {
          sub.name = _decodeTitle(title);
        }
        final interval = int.tryParse(
          response.headers.value('profile-update-interval') ?? '',
        );
        if (interval != null && interval > 0 && sub.autoUpdateHours == 0) {
          sub.autoUpdateHours = interval;
        }
        return body;
      } on Object catch (e) {
        firstError ??= e;
      } finally {
        client.close(force: true);
      }
    }
    throw firstError ?? const HttpException('fetch failed');
  }

  static String _decodeTitle(String title) {
    if (title.startsWith('base64:')) {
      try {
        return utf8.decode(base64.decode(base64.normalize(title.substring(7))));
      } on Object {
        return title;
      }
    }
    return title;
  }

  static void _readUserInfo(ConfigSubscription sub, String? header) {
    if (header == null) return;
    for (final part in header.split(';')) {
      final kv = part.split('=');
      if (kv.length != 2) continue;
      final value = int.tryParse(kv[1].trim()) ?? 0;
      switch (kv[0].trim()) {
        case 'upload':
          sub.upload = value;
        case 'download':
          sub.download = value;
        case 'total':
          sub.total = value;
        case 'expire':
          sub.expire = value > 0
              ? DateTime.fromMillisecondsSinceEpoch(value * 1000)
              : null;
      }
    }
  }

  /// Updates the subscriptions that are due, now and every half hour while
  /// the app runs.
  void startAutoUpdate() {
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(updateDue()),
    );
    unawaited(Future<void>.delayed(const Duration(seconds: 20), updateDue));
  }

  Future<void> updateDue() async {
    for (final sub in [...subscriptions]) {
      if (!sub.due || sub.updating) continue;
      try {
        await updateSubscription(sub);
      } on Object {
        // Shown on the subscription; tried again at the next interval.
        sub.updatedAt = DateTime.now();
      }
    }
  }

  Future<void> updateAll() async {
    for (final sub in [...subscriptions]) {
      try {
        await updateSubscription(sub);
      } on Object {
        // Shown on the subscription.
      }
    }
  }

  /// Chooses [p] for the VPN.
  Future<void> select(ConfigProfile p) async {
    selectedId = p.id;
    _changed();
    await AndroidCore.setCustomProfile(p.link, p.name);
  }

  void setAutoFastest(bool on) {
    autoFastest = on;
    _changed();
  }

  void toggleFavorite(ConfigProfile p) {
    p.favorite = !p.favorite;
    _changed();
  }

  void toggleFavoriteLocation(String code) {
    if (!favoriteLocations.remove(code)) favoriteLocations.add(code);
    _changed();
  }

  Future<void> update(ConfigProfile p, {String? name, String? link}) async {
    if (link != null && link.trim() != p.link) {
      final json = await AndroidCore.customParse(link.trim());
      final found = _parse(json, p.subscriptionId);
      if (found.isEmpty) throw const FormatException('not a valid link');
      final f = found.first;
      p
        ..link = f.link
        ..type = f.type
        ..server = f.server
        ..port = f.port
        ..ms = null
        ..error = '';
      if (name == null || name.trim().isEmpty) p.name = f.name;
    }
    if (name != null && name.trim().isNotEmpty) p.name = name.trim();
    _changed();
    if (p.id == selectedId) await AndroidCore.setCustomProfile(p.link, p.name);
  }

  Future<void> remove(ConfigProfile p) async {
    profiles.remove(p);
    if (p.id == selectedId) {
      selectedId = '';
      if (profiles.isNotEmpty) {
        await select(profiles.first);
      } else {
        await AndroidCore.setCustomProfile('', '');
      }
    }
    _changed();
  }

  /// Tests [list] (all by default): mode 'url' (real delay) or 'tcp'.
  /// With [autoFastest] on, the fastest becomes the chosen one.
  Future<void> test([List<ConfigProfile>? list, String mode = 'url']) async {
    final targets = [...(list ?? profiles)];
    if (targets.isEmpty) return;
    final all = list == null;
    if (all) testingAll = true;
    for (final p in targets) {
      p.testing = true;
    }
    notifyListeners();
    try {
      // In batches, so the figures appear as they come.
      const batch = 24;
      for (var i = 0; i < targets.length; i += batch) {
        final part = targets.sublist(i, math.min(i + batch, targets.length));
        final json = await AndroidCore.customTest(
          jsonEncode([for (final p in part) p.link]),
          mode: mode,
        );
        final results = jsonDecode(json) as List<Object?>;
        for (var k = 0; k < part.length; k++) {
          final r = k < results.length
              ? results[k]! as Map<String, Object?>
              : const <String, Object?>{};
          final ms = r['ms'] is int ? r['ms'] as int : -1;
          part[k]
            ..ms = ms
            ..error = '${r['error'] ?? ''}'
            ..testing = false;
        }
        notifyListeners();
      }
      if (autoFastest) {
        final best = fastest(targets);
        if (best != null && best.id != selectedId) await select(best);
      }
    } finally {
      for (final p in targets) {
        p.testing = false;
      }
      if (all) testingAll = false;
      _changed();
    }
  }

  /// The fastest config that answered among [list].
  ConfigProfile? fastest([List<ConfigProfile>? list]) {
    ConfigProfile? best;
    for (final p in list ?? profiles) {
      final ms = p.ms;
      if (ms == null || ms <= 0) continue;
      if (best == null || ms < best.ms!) best = p;
    }
    return best;
  }

  /// Before connecting with Auto (fastest): tests all and chooses the
  /// fastest. Returns false when none answered.
  Future<bool> chooseFastest() async {
    await test();
    final best = fastest();
    if (best == null) return false;
    await select(best);
    return true;
  }

  /// The subscription of [id], or null.
  ConfigSubscription? subscription(String id) {
    for (final s in subscriptions) {
      if (s.id == id) return s;
    }
    return null;
  }
}
