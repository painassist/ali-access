import 'dart:io';
import 'dart:ui' as ui;

import 'package:arman_vpn/ui/brand.dart';
import 'package:arman_vpn/ui/clay.dart';
import 'package:arman_vpn/ui/shield_button.dart' show ShieldState;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Set CLAY_SHOTS to a folder to save what the home screen looks like.
final _shots = Platform.environment['CLAY_SHOTS'] ?? '';

Future<void> _loadFonts() async {
  final fredoka = FontLoader('Fredoka');
  for (final w in [400, 500, 600, 700]) {
    fredoka.addFont(rootBundle.load('assets/fonts/Fredoka/Fredoka-$w.ttf'));
  }
  await fredoka.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(ByteData.sublistView(icons.readAsBytesSync())),
      );
    await loader.load();
  }
}

Widget _home(ShieldState state, {bool auto = true, bool dot = true}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Brand.theme('Fredoka'),
      home: Scaffold(
        body: ClayHomeLayout(
          labels: const ClayLabels(
            menu: 'Menu',
            notifications: 'Notifications',
            servers: 'Servers',
            autoConnect: 'Auto Connect',
            splitTunneling: 'Split tunneling',
            settings: 'Settings',
            download: 'Download',
            upload: 'Upload',
            ping: 'Ping',
          ),
          chrome: ClayChrome(
            onMenu: () {},
            onBell: () {},
            bellDot: dot,
            onServers: () {},
            onSplit: () {},
            onSettings: () {},
          ),
          data: ClayHomeData(
            state: state,
            statusText: switch (state) {
              ShieldState.connected => 'VPN Connected',
              ShieldState.connecting => 'Connecting…',
              ShieldState.error => 'Blocked',
              ShieldState.off => 'Disconnected',
            },
            powerTooltip: 'Tap to connect',
            onPower: () {},
            down: 16050000,
            up: 5337500,
            pingMs: 28,
            flag: 'DE',
            serverTitle: 'Germany',
            serverSubtitle: 'Frankfurt · #01',
            serverMs: 28,
            onServer: () {},
            autoOn: auto,
            onAuto: () {},
          ),
        ),
      ),
    );

Future<void> _shoot(WidgetTester tester, String name) async {
  if (_shots.isEmpty) return;
  await tester.runAsync(() async {
    for (final e in tester.allElements.toList()) {
      final w = e.widget;
      if (w is Image) await precacheImage(w.image, e);
    }
  });
  await tester.pump();
  await tester.runAsync(() async {
    final render = tester.binding.renderViews.first;
    final layer = render.debugLayer! as OffsetLayer;
    final image = await layer.toImage(
      Offset.zero & (render.size * tester.view.devicePixelRatio),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);

  for (final (name, size) in [
    ('phone', const Size(400, 860)),
    ('small', const Size(360, 640)),
    ('ref', const Size(400, 600)),
    ('tablet', const Size(800, 1280)),
  ]) {
    testWidgets('the clay home lays out on a $name screen', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      for (final state in ShieldState.values) {
        await tester.pumpWidget(_home(state, auto: state.index.isEven));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(ClayPowerButton), findsOneWidget);
        expect(find.text('Germany'), findsOneWidget);
        if (state == ShieldState.connected) await _shoot(tester, name);
        if (name == 'phone') await _shoot(tester, '$name-${state.name}');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the clay drawer and pages', (tester) async {
    tester.view.physicalSize = const Size(400, 860) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Brand.theme('Fredoka'),
        home: Scaffold(
          key: key,
          appBar: AppBar(title: const Text('Settings')),
          drawer: ClayDrawer(
            title: 'Ali Access Max',
            items: [
              (Icons.home_rounded, 'Home', () {}),
              (Icons.language_rounded, 'Servers', () {}),
              null,
              (Icons.gpp_good_rounded, 'Protection', () {}),
              (Icons.settings_rounded, 'Settings', () {}),
            ],
          ),
          body: ClayBackdrop(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GoldCard(
                  highlighted: true,
                  child: SwitchListTile(
                    value: true,
                    onChanged: (_) {},
                    title: const Text('Kill switch'),
                  ),
                ),
                const SizedBox(height: 12),
                GoldCard(
                  child: ListTile(
                    leading: const Icon(Icons.dns_rounded),
                    title: const Text('DNS'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {},
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: () {}, child: const Text('Save')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _shoot(tester, 'page');
    key.currentState!.openDrawer();
    await tester.pumpAndSettle();
    expect(find.text('Protection'), findsOneWidget);
    await _shoot(tester, 'drawer');
  });

  test('a country is found in a config name', () {
    expect(countryCodeFromName('🇩🇪 Frankfurt 01'), 'DE');
    expect(countryCodeFromName('Germany | Frankfurt'), 'DE');
    expect(countryCodeFromName('vless-NL-02'), 'NL');
    expect(countryCodeFromName('my server'), '');
    expect(withoutFlags('🇩🇪 Frankfurt'), 'Frankfurt');
    expect(ClaySignalBars.level(28), 4);
    expect(ClaySignalBars.level(null), 0);
    expect(clayRate(16050000), ('128.4', 'Mbps'));
    expect(clayRate(5337500), ('42.7', 'Mbps'));
  });
}
