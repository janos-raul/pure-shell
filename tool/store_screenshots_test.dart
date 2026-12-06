// Pure-Shell - an open-source SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Renders Microsoft Store screenshots from the app's real screens, in Windows
// mode, with made-up demo hosts (example.com, documentation IP ranges), so no
// real host, key or session of the user ends up in a listing image.
//
//   flutter test tool/store_screenshots_test.dart --dart-define=SHOTS_OUT=debug/img/v1.5.0
//
// Output: 1920x1080 PNGs (1280x720 logical at 1.5x). Needs the Windows fonts
// (Segoe UI, Consolas) and Flutter's Material Icons font; without SHOTS_OUT it
// does nothing. Not part of the normal test suite (it lives in tool/).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pureshell/core/hosts/host.dart';
import 'package:pureshell/core/hosts/host_repository.dart';
import 'package:pureshell/core/hosts/known_hosts.dart';
import 'package:pureshell/core/keys/key_repository.dart';
import 'package:pureshell/core/keys/key_service.dart';
import 'package:pureshell/core/keys/keystore_api.dart';
import 'package:pureshell/core/lock/app_lock_controller.dart';
import 'package:pureshell/core/lock/app_lock_settings.dart';
import 'package:pureshell/core/snippets/snippet.dart';
import 'package:pureshell/core/snippets/snippet_repository.dart';
import 'package:pureshell/core/ssh/session_keeper.dart';
import 'package:pureshell/core/ssh/ssh_connection.dart';
import 'package:pureshell/core/storage/screenshot_settings.dart';
import 'package:pureshell/core/storage/secure_store.dart';
import 'package:pureshell/core/storage/terminal_settings.dart';
import 'package:pureshell/ui/help/help_screen.dart';
import 'package:pureshell/ui/hosts/host_edit_screen.dart';
import 'package:pureshell/ui/hosts/host_keys_screen.dart';
import 'package:pureshell/ui/hosts/host_list_screen.dart';
import 'package:pureshell/ui/keys/keys_screen.dart';
import 'package:pureshell/ui/lock/app_lock_gate.dart';
import 'package:pureshell/ui/terminal/direct_input.dart';
import 'package:pureshell/ui/terminal/terminal_screen.dart';
import 'package:pureshell/ui/theme.dart';

import '../test/fake_keystore.dart';

const _out = String.fromEnvironment('SHOTS_OUT');
const _logical = Size(1280, 720);
const _ratio = 1.5;
final _shot = GlobalKey();

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File(f).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  const w = r'C:\Windows\Fonts';
  final ui = ['$w\\segoeui.ttf', '$w\\seguisb.ttf', '$w\\segoeuib.ttf'];
  await _loadFont('Segoe UI', ui);
  final mono = ['$w\\consola.ttf', '$w\\consolab.ttf'];
  await _loadFont('Consolas', mono);
  await _loadFont('monospace', mono);
  await _loadFont('Segoe Fluent Icons', ['$w\\SegoeIcons.ttf']);
  // flutter_tester.exe lives under <flutter>\bin\cache\artifacts\engine\...
  var dir = File(Platform.resolvedExecutable).parent;
  const icons = r'bin\cache\artifacts\material_fonts\materialicons-regular.otf';
  while (!File('${dir.path}\\$icons').existsSync()) {
    if (dir.parent.path == dir.path) throw StateError('no Material Icons font');
    dir = dir.parent;
  }
  await _loadFont('MaterialIcons', ['${dir.path}\\$icons']);
}

final _nav = GlobalKey<NavigatorState>();
// Decoded once in setUpAll (real async there), drawn with RawImage: going
// through the image cache inside a widget test hung.
late ui.Image _icon;

Future<void> _loadIcon() async {
  final bytes = File(r'windows\runner\resources\app_icon.ico')
      .readAsBytesSync();
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 24,
    targetHeight: 24,
  );
  _icon = (await codec.getNextFrame()).image;
}

/// The Windows 11 title bar of the app's window (dark mode), as in the
/// earlier hand-made listing shots: icon, "Pure-Shell", min/max/close.
class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    Widget glyph(int code) => SizedBox(
      width: 46,
      child: Center(
        child: Text(
          String.fromCharCode(code),
          style: const TextStyle(
            fontFamily: 'Segoe Fluent Icons',
            fontSize: 10,
            color: Colors.white,
          ),
        ),
      ),
    );
    return Material(
      color: const Color(0xFF202020),
      child: SizedBox(
        height: 32,
        child: Row(
          children: [
            const SizedBox(width: 10),
            RawImage(image: _icon, width: 16, height: 16),
            const SizedBox(width: 10),
            const Text(
              'Pure-Shell',
              style: TextStyle(
                fontFamily: 'Segoe UI',
                fontSize: 12,
                color: Colors.white,
              ),
            ),
            const Spacer(),
            glyph(0xE921),
            glyph(0xE922),
            glyph(0xE8BB),
          ],
        ),
      ),
    );
  }
}

Widget _app(Widget home, {AppLockController? lock}) => RepaintBoundary(
  key: _shot,
  child: MaterialApp(
    navigatorKey: _nav,
    debugShowCheckedModeBanner: false,
    theme: pureShellTheme(),
    builder: (context, child) => Column(
      children: [
        const _TitleBar(),
        Expanded(
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(size: Size(_logical.width, _logical.height - 32)),
            child: child!,
          ),
        ),
      ],
    ),
    home: lock == null ? home : AppLockScope(controller: lock, child: home),
  ),
);

Future<void> _save(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  await t.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _ratio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_out/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

class _Window implements WindowSecurity {
  @override
  Future<void> setSecure(bool secure) async {}
}

class _FakeSession implements SSHSession {
  final outC = StreamController<Uint8List>();
  final doneC = Completer<void>();
  final _in = StreamController<Uint8List>();

  _FakeSession() {
    _in.stream.listen((_) {});
  }

  @override
  StreamSink<Uint8List> get stdin => _in.sink;
  @override
  Stream<Uint8List> get stdout => outC.stream;
  @override
  Stream<Uint8List> get stderr => const Stream.empty();
  @override
  Future<void> get done => doneC.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Connection extends SshConnection {
  _Connection(Host host, MemorySecureStore store)
    : super(
        host: host,
        knownHosts: KnownHostsStore(store),
        onTrustPrompt: (key, closed) async => true,
      );

  _FakeSession? fake;

  @override
  SSHSession? get session => fake;
  @override
  Future<SSHSession> openShell(int columns, int rows) async =>
      fake = _FakeSession();
  @override
  void resize(int columns, int rows) {}
  @override
  void close() {}
}

// Demo data: reserved example names and documentation addresses only.
const _hosts = [
  Host(
    id: 'h1',
    label: 'Production web',
    hostname: 'web1.example.com',
    username: 'deploy',
    authMethod: AuthMethod.key,
    colorTag: 'magenta',
  ),
  Host(
    id: 'h2',
    label: 'Staging',
    hostname: 'staging.example.com',
    username: 'deploy',
    authMethod: AuthMethod.key,
    colorTag: 'blue',
  ),
  Host(
    id: 'h3',
    label: 'Database',
    hostname: 'db.example.net',
    username: 'admin',
    port: 2222,
    authMethod: AuthMethod.key,
    colorTag: 'lilac',
  ),
  Host(
    id: 'h4',
    label: 'Raspberry Pi',
    hostname: '192.168.1.40',
    username: 'pi',
    colorTag: 'cyan',
  ),
  Host(
    id: 'h5',
    label: 'Build box',
    hostname: '198.51.100.23',
    username: 'ci',
    authMethod: AuthMethod.key,
  ),
];

const _fingerprints = {
  'h1': 'SHA256:q3Vt0bLx9mYc2fKp7R1sWdE4hN8uJzA6gT5oIeHrC0M',
  'h2': 'SHA256:Zk8pN2wQ4rT6yU1iO3aS5dF7gH9jK0lXcVbM2nB4vCx',
  'h3': 'SHA256:mR7tY2uI9oP1aS3dF5gH6jK8lZ0xC4vB7nM1qW3eR5t',
  'h5': 'SHA256:Lp4oK9iJ2uH7yG5tF3rD1eS8wA6qZ0xC2vB4nM7mQ9e',
};

const _esc = '\x1b';
const _g = '$_esc[1;32m', _b = '$_esc[1;34m', _y = '$_esc[33m';
const _r = '$_esc[31m', _c = '$_esc[36m', _o = '$_esc[0m';
const _prompt = '${_g}deploy@web1$_o:$_b~$_o\$ ';

String _sessionText() {
  final s = StringBuffer()
    ..write(
      'Welcome to Ubuntu 26.04 LTS (GNU/Linux 7.0.0-14-generic x86_64)\r\n\r\n',
    )
    ..write('  System load:  0.08              Processes:             142\r\n')
    ..write('  Usage of /:   37.4% of 78.12GB  Users logged in:       1\r\n')
    ..write(
      '  Memory usage: 41%               IPv4 address for eth0: 203.0.113.10\r\n\r\n',
    )
    ..write('Last login: Sat Dec  5 21:14:02 2026 from 198.51.100.7\r\n')
    ..write('${_prompt}systemctl status nginx --no-pager | head -4\r\n')
    ..write(
      '$_g●$_o nginx.service - A high performance web server and a reverse proxy server\r\n',
    )
    ..write(
      '     Loaded: loaded (/usr/lib/systemd/system/nginx.service; enabled; preset: enabled)\r\n',
    )
    ..write(
      '     Active: $_g${'active (running)'}$_o since Sat 2026-12-05 08:02:11 UTC; 1 day 3h ago\r\n',
    )
    ..write('   Main PID: 1187 (nginx)\r\n')
    ..write('${_prompt}df -h -x tmpfs\r\n')
    ..write('Filesystem      Size  Used Avail Use% Mounted on\r\n')
    ..write('/dev/sda1        79G   30G   46G  40% /\r\n')
    ..write('/dev/sda15      105M  6.1M   99M   6% /boot/efi\r\n')
    ..write('/dev/sdb1       492G  211G  256G  46% /var/www\r\n')
    ..write('${_prompt}free -h\r\n')
    ..write(
      '               total        used        free      shared  buff/cache   available\r\n',
    )
    ..write(
      'Mem:           7.7Gi       3.1Gi       1.2Gi        64Mi       3.7Gi       4.6Gi\r\n',
    )
    ..write('Swap:          2.0Gi          0B       2.0Gi\r\n')
    ..write('${_prompt}tail -n 12 /var/log/nginx/error.log\r\n');
  const lines = [
    ('08:41:07', 'warn', 'upstream response is buffered to a temporary file'),
    (
      '09:15:22',
      'error',
      'connect() failed (111: Connection refused) while connecting to upstream',
    ),
    ('09:15:23', 'notice', 'upstream server temporarily disabled'),
    (
      '10:02:48',
      'warn',
      'client intended to send too large body: 15728640 bytes',
    ),
    (
      '11:37:05',
      'error',
      'open() "/var/www/html/favicon.ico" failed (2: No such file or directory)',
    ),
    ('12:20:19', 'notice', 'signal process started'),
    (
      '13:05:41',
      'error',
      'upstream timed out (110: Connection timed out) while reading response header',
    ),
    (
      '14:48:30',
      'warn',
      'an upstream response is buffered to a temporary file',
    ),
    ('16:12:57', 'notice', 'gracefully shutting down'),
    ('16:12:58', 'notice', 'start worker processes'),
    (
      '18:33:14',
      'error',
      'SSL_do_handshake() failed (SSL: error:0A00010B:SSL routines::wrong version number)',
    ),
    (
      '20:09:02',
      'warn',
      'conflicting server name "www.example.com" on 0.0.0.0:80, ignored',
    ),
  ];
  for (final (time, level, msg) in lines) {
    final col = level == 'error' ? _r : (level == 'warn' ? _y : _c);
    s.write('2026/12/06 $time $col[$level]$_o 1187#1187: $msg\r\n');
  }
  s.write(_prompt);
  return s.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemorySecureStore store;
  late HostRepository hosts;
  late KnownHostsStore known;
  late KeyService keys;
  late AppLockController lock;

  setUpAll(() async {
    if (_out.isEmpty) return;
    await _loadFonts();
    await _loadIcon();
  });

  setUp(() async {
    store = MemorySecureStore();
    known = KnownHostsStore(store);
    hosts = HostRepository(store, knownHosts: known);
    // A Windows Hello key in the TPM, as on a real PC (the fake's default is
    // an Android TEE key).
    final keystore = FakeKeystore()..level = SecurityLevel.tpm;
    keys = KeyService(keystore, KeyRepository(store));
    lock = AppLockController(keystore, AppLockSettings(store));
    await lock.init();
    if (lock.locked) await lock.unlock();
    final key = await keys.generate(name: 'Windows Hello key');
    // Past the one-time "Keys can be lost" notice, so Create key opens the
    // dialog itself.
    await keys.markLossNoticeShown();
    for (final h in _hosts) {
      await hosts.upsert(
        h.authMethod == AuthMethod.key ? h.copyWith(keyId: key.id) : h,
      );
    }
    for (final e in _fingerprints.entries) {
      final h = _hosts.firstWhere((h) => h.id == e.key);
      await known.trust(
        h.hostname,
        h.port,
        HostKey(
          type: e.key == 'h3' ? 'ecdsa-sha2-nistp256' : 'ssh-ed25519',
          fingerprint: e.value,
        ),
      );
    }
    final snippets = SnippetRepository(store);
    const demo = [
      Snippet(
        id: 's1',
        name: 'Restart nginx',
        text: 'sudo systemctl restart nginx',
        hostId: 'h1',
        mode: SnippetMode.run,
        confirm: true,
      ),
      Snippet(
        id: 's2',
        name: 'Follow the error log',
        text: 'tail -f /var/log/nginx/error.log',
        hostId: 'h1',
        mode: SnippetMode.run,
      ),
      Snippet(
        id: 's3',
        name: 'Disk usage',
        text: 'df -h -x tmpfs',
        mode: SnippetMode.run,
      ),
      Snippet(
        id: 's4',
        name: 'Update packages',
        text: 'sudo apt update && sudo apt upgrade',
        confirm: true,
      ),
      Snippet(
        id: 's5',
        name: 'Biggest folders here',
        text: 'du -sh * | sort -h | tail',
      ),
    ];
    for (final s in demo) {
      await snippets.upsert(s);
    }
  });

  Future<void> run(WidgetTester t, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    t.view.physicalSize = _logical * _ratio;
    t.view.devicePixelRatio = _ratio;
    final messenger = t.binding.defaultBinaryMessenger;
    for (final ch in [DirectInput.channelName, SessionKeeper.channelName]) {
      messenger.setMockMethodCallHandler(MethodChannel(ch), (c) async => null);
    }
    try {
      await body();
    } finally {
      for (final ch in [DirectInput.channelName, SessionKeeper.channelName]) {
        messenger.setMockMethodCallHandler(MethodChannel(ch), null);
      }
      t.view.reset();
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<_Connection> session(WidgetTester t) async {
    final host = (await hosts.list()).firstWhere((h) => h.id == 'h1');
    final conn = _Connection(host, store);
    await t.pumpWidget(
      _app(
        TerminalScreen(
          host: host,
          connection: conn,
          settings: TerminalSettings(store),
          snippets: SnippetRepository(store),
        ),
        lock: lock,
      ),
    );
    await t.pumpAndSettle();
    conn.fake!.outC.add(utf8.encode(_sessionText()));
    await t.pumpAndSettle();
    return conn;
  }

  Widget hostList() => HostListScreen(
    hosts: hosts,
    snippets: SnippetRepository(store),
    knownHosts: known,
    settings: TerminalSettings(store),
    keyService: keys,
    lock: lock,
    screenshots: ScreenshotSettings(store, _Window()),
  );

  // Opens [screen] the way the app does: on top of the host list, so it has
  // its back arrow.
  Future<void> pushOverHostList(WidgetTester t, Widget screen) async {
    await t.pumpWidget(_app(hostList(), lock: lock));
    await t.pumpAndSettle();
    unawaited(
      _nav.currentState!.push(MaterialPageRoute(builder: (_) => screen)),
    );
    await t.pumpAndSettle();
  }

  testWidgets('1 host list', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      await t.pumpWidget(_app(hostList(), lock: lock));
      await _save(t, '1-hosts');
    });
  });

  testWidgets('2 session', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      final conn = await session(t);
      await _save(t, '2-session');
      conn.fake!.doneC.complete();
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('3 search', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      final conn = await session(t);
      await t.tap(find.byKey(const ValueKey('search-button')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('search-field')), 'upstream');
      await t.pumpAndSettle();
      await _save(t, '3-search');
      conn.fake!.doneC.complete();
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('4 host keys', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      await pushOverHostList(
        t,
        HostKeysScreen(hosts: hosts, knownHosts: known),
      );
      await _save(t, '4-host-keys');
    });
  });

  testWidgets('5 edit host', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      final host = (await hosts.list()).firstWhere((h) => h.id == 'h1');
      await pushOverHostList(
        t,
        HostEditScreen(
          hosts: hosts,
          knownHosts: known,
          keyService: keys,
          snippets: SnippetRepository(store),
          host: host,
        ),
      );
      await _save(t, '5-edit-host');
    });
  });

  testWidgets('6 create key', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      await pushOverHostList(
        t,
        KeysScreen(keyService: keys, startCreating: true),
      );
      await _save(t, '6-create-key');
    });
  });

  testWidgets('7 snippets', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      final conn = await session(t);
      await t.tap(find.byTooltip('Snippets'));
      await t.pumpAndSettle();
      await _save(t, '7-snippets');
      conn.fake!.doneC.complete();
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('8 help', skip: _out.isEmpty, (t) async {
    await run(t, () async {
      await pushOverHostList(t, const HelpScreen());
      await _save(t, '8-help');
    });
  });
}
