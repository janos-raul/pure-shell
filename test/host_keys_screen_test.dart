import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pureshell/core/hosts/host.dart';
import 'package:pureshell/core/hosts/host_repository.dart';
import 'package:pureshell/core/hosts/known_hosts.dart';
import 'package:pureshell/core/storage/secure_store.dart';
import 'package:pureshell/ui/hosts/host_keys_screen.dart';

void main() {
  const keyA = HostKey(type: 'ssh-ed25519', fingerprint: 'SHA256:AAAA');
  const keyB = HostKey(type: 'ecdsa-sha2-nistp256', fingerprint: 'SHA256:BBBB');

  late MemorySecureStore store;
  late HostRepository hosts;
  late KnownHostsStore known;

  setUp(() {
    store = MemorySecureStore();
    hosts = HostRepository(store);
    known = KnownHostsStore(store);
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        home: HostKeysScreen(hosts: hosts, knownHosts: known),
      ),
    );
    await t.pumpAndSettle();
  }

  test('listAll returns every trusted key by hostname:port', () async {
    expect(await known.listAll(), isEmpty);
    await known.trust('Example.com', 22, keyA);
    await known.trust('lab.example', 2222, keyB);
    expect(await known.listAll(), {
      'example.com:22': keyA,
      'lab.example:2222': keyB,
    });
  });

  testWidgets('no hosts: says so', (t) async {
    await open(t);
    expect(find.text('No hosts yet.'), findsOneWidget);
  });

  testWidgets('each host shows its key type and fingerprint, or none yet', (
    t,
  ) async {
    await hosts.upsert(
      const Host(id: '1', label: 'Web', hostname: 'example.com', username: 'u'),
    );
    await hosts.upsert(
      const Host(
        id: '2',
        label: 'Lab',
        hostname: 'lab.example',
        port: 2222,
        username: 'u',
      ),
    );
    await known.trust('example.com', 22, keyA);
    await open(t);

    expect(find.text('Web'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);
    expect(find.text('ssh-ed25519'), findsOneWidget);
    expect(find.text('SHA256:AAAA'), findsOneWidget);
    expect(find.text('Lab'), findsOneWidget);
    expect(find.text('lab.example:2222'), findsOneWidget);
    expect(
      find.text('None yet. You will be asked on first connection.'),
      findsOneWidget,
    );
    expect(find.text('Remove trusted key'), findsOneWidget);
    expect(find.textContaining('Same address as'), findsNothing);
  });

  testWidgets('a pinned key no saved host uses is still listed', (t) async {
    await known.trust('old.example', 22, keyB);
    await hosts.upsert(
      const Host(id: '1', label: 'Web', hostname: 'example.com', username: 'u'),
    );
    await open(t);
    expect(find.text('Not a saved host'), findsOneWidget);
    expect(find.text('old.example'), findsOneWidget);
    expect(find.text('SHA256:BBBB'), findsOneWidget);
  });

  testWidgets('removing asks first; Cancel keeps the key', (t) async {
    await hosts.upsert(
      const Host(id: '1', label: 'Web', hostname: 'example.com', username: 'u'),
    );
    await known.trust('example.com', 22, keyA);
    await open(t);

    await t.tap(find.text('Remove trusted key'));
    await t.pumpAndSettle();
    expect(find.text('Remove trusted host key?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(await known.get('example.com', 22), keyA);
    expect(find.text('SHA256:AAAA'), findsOneWidget);
  });

  testWidgets('confirming removes the key and the row says none yet', (
    t,
  ) async {
    await hosts.upsert(
      const Host(id: '1', label: 'Web', hostname: 'example.com', username: 'u'),
    );
    await hosts.upsert(
      const Host(id: '2', label: 'Lab', hostname: 'lab.example', username: 'u'),
    );
    await known.trust('example.com', 22, keyA);
    await known.trust('lab.example', 22, keyB);
    await open(t);

    await t.tap(find.text('Remove trusted key').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Remove'));
    await t.pumpAndSettle();

    expect(await known.get('example.com', 22), isNull);
    expect(await known.get('lab.example', 22), keyB, reason: 'only that one');
    expect(find.text('SHA256:AAAA'), findsNothing);
    expect(find.text('SHA256:BBBB'), findsOneWidget);
    expect(
      find.text('None yet. You will be asked on first connection.'),
      findsOneWidget,
    );
  });

  testWidgets('two hosts at the same address both show its key', (t) async {
    await hosts.upsert(
      const Host(
        id: '1',
        label: 'One',
        hostname: 'same.example',
        username: 'a',
      ),
    );
    await hosts.upsert(
      const Host(
        id: '2',
        label: 'Two',
        hostname: 'Same.Example',
        username: 'b',
      ),
    );
    await known.trust('same.example', 22, keyA);
    await open(t);
    expect(find.text('SHA256:AAAA'), findsNWidgets(2));
    expect(find.text('Not a saved host'), findsNothing);
    expect(find.textContaining('Same address as Two'), findsOneWidget);
    expect(find.textContaining('Same address as One'), findsOneWidget);
  });
}
