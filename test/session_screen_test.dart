// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pureshell/core/hosts/host.dart';
import 'package:pureshell/core/hosts/known_hosts.dart';
import 'package:pureshell/core/keys/keystore_api.dart';
import 'package:pureshell/core/lock/app_lock_controller.dart';
import 'package:pureshell/core/lock/app_lock_settings.dart';
import 'package:pureshell/core/ssh/ssh_connection.dart';
import 'package:pureshell/core/storage/secure_store.dart';
import 'package:pureshell/core/storage/terminal_settings.dart';
import 'package:pureshell/ui/host_colors.dart';
import 'package:pureshell/ui/lock/app_lock_gate.dart';
import 'package:pureshell/ui/private_input.dart';
import 'package:pureshell/core/ssh/session_keeper.dart';
import 'package:pureshell/ui/terminal/direct_input.dart';
import 'package:pureshell/ui/terminal/terminal_screen.dart';

import 'fake_keystore.dart';

const _host = Host(
  id: '1',
  label: 'Test',
  hostname: 'example.com',
  username: 'u',
);

class _FakeSession implements SSHSession {
  final stdinData = StreamController<Uint8List>();
  final outC = StreamController<Uint8List>();
  final doneC = Completer<void>();
  final sent = <int>[];

  _FakeSession() {
    stdinData.stream.listen(sent.addAll);
  }

  @override
  StreamSink<Uint8List> get stdin => stdinData.sink;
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
  _Connection(MemorySecureStore store)
    : super(
        host: _host,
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> sessionCalls;
  late _Connection conn;
  late AppLockController lock;
  late MemorySecureStore store;
  var notificationsAllowed = true;

  List<int> counts() => [
    for (final c in sessionCalls.where((c) => c.method == 'update'))
      (c.arguments as Map)['count'] as int,
  ];

  Future<void> pumpScreen(WidgetTester t, {Host host = _host}) async {
    PromptTracker.active.value = 0;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel(DirectInput.channelName),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel(SessionKeeper.channelName),
      (call) async {
        sessionCalls.add(call);
        if (call.method == 'notificationsAllowed') return notificationsAllowed;
        if (call.method == 'requestNotifications') return true;
        return null;
      },
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel(DirectInput.channelName),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel(SessionKeeper.channelName),
        null,
      );
    });
    conn = _Connection(store);
    lock = AppLockController(FakeKeystore(), AppLockSettings(store));
    await lock.init();
    if (lock.locked) await lock.unlock();
    await t.pumpWidget(
      MaterialApp(
        home: AppLockScope(
          controller: lock,
          child: TerminalScreen(
            host: host,
            connection: conn,
            settings: TerminalSettings(store),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() async {
    sessionCalls = [];
    store = MemorySecureStore();
    notificationsAllowed = true;
    await SessionKeeper.instance.setEnabled(true);
  });

  Future<void> disconnectAllFromNotification(WidgetTester t) async {
    final data = const StandardMethodCodec().encodeMethodCall(
      const MethodCall('disconnectAll'),
    );
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      SessionKeeper.channelName,
      data,
      (_) {},
    );
    await t.pumpAndSettle();
  }

  testWidgets('a connected session is counted, an ended one is not', (t) async {
    await pumpScreen(t);
    expect(counts(), [1]);
    conn.fake!.doneC.complete();
    await t.pumpAndSettle();
    expect(counts(), [1, 0]);
  });

  testWidgets('leaving the screen stops counting', (t) async {
    await pumpScreen(t);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(counts(), [1, 0]);
  });

  testWidgets('Disconnect all ends the session, even with the app locked', (
    t,
  ) async {
    await pumpScreen(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    await disconnectAllFromNotification(t);
    expect(counts().last, 0);
    expect(SessionKeeper.instance.count, 0);
    // (A paused app draws no frames: look at the banner once it is back.)
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Disconnected from the notification.'), findsOneWidget);
  });

  testWidgets('the notification is explained once, after the first connect', (
    t,
  ) async {
    notificationsAllowed = false;
    await pumpScreen(t);
    expect(find.text('Keep sessions alive'), findsOneWidget);
    expect(
      find.textContaining('never shows hostnames, usernames or terminal'),
      findsOneWidget,
    );
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(sessionCalls.map((c) => c.method), contains('requestNotifications'));
    expect(await TerminalSettings(store).loadNotificationAsked(), isTrue);

    // Same store, next connect: not asked again.
    sessionCalls.clear();
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    conn = _Connection(store);
    await t.pumpWidget(
      MaterialApp(
        home: AppLockScope(
          controller: lock,
          child: TerminalScreen(
            host: _host,
            connection: conn,
            settings: TerminalSettings(store),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Keep sessions alive'), findsNothing);
    expect(
      sessionCalls.map((c) => c.method),
      isNot(contains('requestNotifications')),
    );
  });

  testWidgets('"Not now" never blocks and asks nothing', (t) async {
    notificationsAllowed = false;
    await pumpScreen(t);
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
    expect(
      sessionCalls.map((c) => c.method),
      isNot(contains('requestNotifications')),
    );
    expect(counts(), [1]); // still counted: the service runs regardless
  });

  testWidgets('keep-alive switched off: no explanation', (t) async {
    notificationsAllowed = false;
    // No mock native side yet: let the unhandled call finish in real time.
    await t.runAsync(() => SessionKeeper.instance.setEnabled(false));
    await pumpScreen(t);
    expect(find.text('Keep sessions alive'), findsNothing);
    expect(counts().last, 0); // the native side is told 0
  });

  group('host colour', () {
    const colored = Host(
      id: '2',
      label: 'Prod',
      hostname: 'example.com',
      username: 'u',
      colorTag: 'magenta',
    );

    // The test window is landscape by default, which hides the top bar.
    void portrait(WidgetTester t) {
      t.view.physicalSize = const Size(600, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('None: no stripe, plain Disconnect dialog', (t) async {
      portrait(t);
      await pumpScreen(t, host: _host.copyWith(colorTag: noHostColor));
      expect(find.byKey(const ValueKey('host-color-stripe')), findsNothing);
      await t.tap(find.byTooltip('Disconnect'));
      await t.pumpAndSettle();
      expect(find.text('Disconnect?'), findsOneWidget);
    });

    testWidgets('a host with nothing stored gets the default grey', (t) async {
      portrait(t);
      await pumpScreen(t);
      final stripe = t.widget<ColoredBox>(
        find.byKey(const ValueKey('host-color-stripe')),
      );
      expect(stripe.color, hostColorOf('grey')!.color);
    });

    testWidgets('the colour shows as a stripe and on the host name', (t) async {
      portrait(t);
      await pumpScreen(t, host: colored);
      final stripe = t.widget<ColoredBox>(
        find.byKey(const ValueKey('host-color-stripe')),
      );
      expect(stripe.color, hostColorOf('magenta')!.color);
      final name = t.widget<Text>(find.text('Prod'));
      expect(name.style?.color, hostColorOf('magenta')!.color);
    });

    testWidgets('the Disconnect dialog carries the colour, nothing else', (
      t,
    ) async {
      portrait(t);
      await pumpScreen(t, host: colored);
      await t.tap(find.byTooltip('Disconnect'));
      await t.pumpAndSettle();
      final title = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(RichText),
      );
      final spans = <TextSpan>[];
      for (final w in t.widgetList<RichText>(title)) {
        w.text.visitChildren((span) {
          if (span is TextSpan && span.text == 'Prod') spans.add(span);
          return true;
        });
      }
      expect(spans, hasLength(1));
      expect(spans.single.style?.color, hostColorOf('magenta')!.color);
      expect(find.text('Stay'), findsOneWidget);
    });
  });

  group('scrollback search', () {
    void portrait(WidgetTester t) {
      t.view.physicalSize = const Size(600, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    Future<void> showOutput(WidgetTester t, String text) async {
      conn.fake!.outC.add(Uint8List.fromList(utf8.encode(text)));
      await t.pumpAndSettle();
    }

    Future<void> openSearch(WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey('search-button')));
      await t.pumpAndSettle();
    }

    String count(WidgetTester t) =>
        t.widget<Text>(find.byKey(const ValueKey('search-count'))).data!;

    testWidgets('the search button opens a field; typing counts matches', (
      t,
    ) async {
      portrait(t);
      await pumpScreen(t);
      await showOutput(t, 'alpha\r\nbeta\r\nalpha two\r\n');
      expect(find.byKey(const ValueKey('search-field')), findsNothing);
      await openSearch(t);
      expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
      expect(find.text('Test'), findsNothing, reason: 'the title is replaced');

      await t.enterText(find.byKey(const ValueKey('search-field')), 'ALPHA');
      await t.pump();
      expect(count(t), '2 of 2', reason: 'newest first, case ignored');
      await t.tap(find.byKey(const ValueKey('search-previous')));
      await t.pump();
      expect(count(t), '1 of 2');
      await t.tap(find.byKey(const ValueKey('search-next')));
      await t.pump();
      expect(count(t), '2 of 2');

      await t.enterText(find.byKey(const ValueKey('search-field')), 'zzz');
      await t.pump();
      expect(count(t), 'No matches');
    });

    testWidgets('closing restores the title and the buttons', (t) async {
      portrait(t);
      await pumpScreen(t);
      await showOutput(t, 'alpha\r\n');
      await openSearch(t);
      await t.enterText(find.byKey(const ValueKey('search-field')), 'alpha');
      await t.tap(find.byKey(const ValueKey('search-close')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('search-field')), findsNothing);
      expect(find.text('Test'), findsOneWidget);
      expect(find.byKey(const ValueKey('search-button')), findsOneWidget);
      expect(find.byTooltip('Disconnect'), findsOneWidget);
    });

    testWidgets('Back closes the search first, then asks to disconnect', (
      t,
    ) async {
      portrait(t);
      await pumpScreen(t);
      await openSearch(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('search-field')), findsNothing);
      expect(find.text('Stay'), findsNothing, reason: 'no dialog yet');

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        find.text('Stay'),
        findsOneWidget,
        reason: 'the Disconnect dialog',
      );
    });

    testWidgets('the query is not kept after closing', (t) async {
      portrait(t);
      await pumpScreen(t);
      await showOutput(t, 'alpha\r\n');
      await openSearch(t);
      await t.enterText(find.byKey(const ValueKey('search-field')), 'alpha');
      await t.tap(find.byKey(const ValueKey('search-close')));
      await t.pumpAndSettle();
      await openSearch(t);
      final field = t.widget<PrivateTextFormField>(
        find.byKey(const ValueKey('search-field')),
      );
      expect(field.controller!.text, isEmpty);
      expect(find.byKey(const ValueKey('search-count')), findsOneWidget);
      expect(count(t), isEmpty);
    });
  });
}
