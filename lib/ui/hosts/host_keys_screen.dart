// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:material_ui/material_ui.dart';

import '../../core/hosts/host_repository.dart';
import '../../core/hosts/known_hosts.dart';
import '../theme.dart';
import 'host_key_dialogs.dart';

/// One row of the Host keys screen: a saved host (or a pinned address no
/// saved host uses) and the key trusted for it, if any.
class _Row {
  const _Row({
    required this.title,
    required this.address,
    required this.hostname,
    required this.port,
    this.key,
    this.sharedWith = const [],
  });

  final String title;
  final String address;
  final String hostname;
  final int port;
  final HostKey? key;

  /// Labels of the other saved hosts at the same hostname and port. They share
  /// this one key.
  final List<String> sharedWith;
}

/// All trusted host keys in one place: for each saved host, the key type and
/// SHA-256 fingerprint Pure-Shell pinned on the first connection, with a
/// button to forget it. Edit host has the same button for one host.
class HostKeysScreen extends StatefulWidget {
  const HostKeysScreen({
    super.key,
    required this.hosts,
    required this.knownHosts,
  });

  final HostRepository hosts;
  final KnownHostsStore knownHosts;

  @override
  State<HostKeysScreen> createState() => _HostKeysScreenState();
}

class _HostKeysScreenState extends State<HostKeysScreen> {
  List<_Row>? _rows;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final hosts = await widget.hosts.list();
    final keys = await widget.knownHosts.listAll();
    // A key belongs to an address, so two hosts with the same hostname and
    // port show the same key.
    final used = <String>{};
    final rows = <_Row>[];
    for (final h in hosts) {
      final entry = KnownHostsStore.entryKey(h.hostname, h.port);
      used.add(entry);
      rows.add(
        _Row(
          title: h.label,
          address: _address(h.hostname, h.port),
          hostname: h.hostname,
          port: h.port,
          key: keys[entry],
          sharedWith: [
            for (final o in hosts)
              if (o.id != h.id &&
                  KnownHostsStore.entryKey(o.hostname, o.port) == entry)
                o.label,
          ],
        ),
      );
    }
    // A pinned key no saved host uses (for example its host was edited to
    // another address): still shown, so nothing trusted is hidden.
    for (final e in keys.entries.where((e) => !used.contains(e.key))) {
      final cut = e.key.lastIndexOf(':');
      final name = e.key.substring(0, cut);
      final port = int.tryParse(e.key.substring(cut + 1)) ?? 22;
      rows.add(
        _Row(
          title: 'Not a saved host',
          address: _address(name, port),
          hostname: name,
          port: port,
          key: e.value,
        ),
      );
    }
    if (mounted) setState(() => _rows = rows);
  }

  static String _address(String host, int port) =>
      port == 22 ? host : '$host:$port';

  Future<void> _forget(_Row row) async {
    if (!await confirmRemoveTrustedKey(context)) return;
    await widget.knownHosts.remove(row.hostname, row.port);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('Host keys')),
      body: rows == null
          ? const SizedBox.shrink()
          : rows.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No hosts yet.'),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'The key each server showed when you first connected. '
                  'Every later connection must present the same one.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final row in rows) _rowView(context, row),
              ],
            ),
    );
  }

  Widget _rowView(BuildContext context, _Row row) {
    final key = row.key;
    return Padding(
      key: ValueKey('host-key-${row.address}'),
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.title, style: Theme.of(context).textTheme.titleMedium),
          Text(row.address, style: monoStyle),
          const SizedBox(height: 8),
          if (key == null)
            const Text('None yet. You will be asked on first connection.')
          else ...[
            Text(key.type, style: monoStyle),
            SelectableText(key.fingerprint, style: monoStyle),
            if (row.sharedWith.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Same address as ${row.sharedWith.join(', ')}: they share this '
                'key, so removing it removes it for all of them.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton(
              style: destructiveOutlineStyle(),
              onPressed: () => _forget(row),
              child: const Text('Remove trusted key'),
            ),
          ],
        ],
      ),
    );
  }
}
