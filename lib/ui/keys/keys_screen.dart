// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

import '../../core/keys/key_service.dart';
import '../../core/keys/keystore_api.dart';
import '../../core/keys/ssh_ec_encoding.dart';
import '../../core/keys/ssh_key.dart';
import '../../core/platform_support.dart';
import '../private_input.dart';
import 'key_detail_screen.dart';
import 'key_widgets.dart';

/// Shown once, before the first key is created (and mirrored in the README).
const keyLossNotice =
    'Keys are destroyed if you uninstall Pure-Shell, clear its data, or '
    'reinstall it signed with a different key (for example a build from '
    'another source). They are not backed up and cannot be recovered or '
    'exported. Keep another way into your servers, such as a password or a '
    'second key.';

/// The same notice for the Windows build.
const helloKeyNotice =
    'This key is tied to your Windows Hello PIN. If Windows Hello is reset, '
    'the key is permanently lost. Keep a second key or another way into your '
    'servers.';

const windowsKeyLossNotice =
    'Keys are destroyed if Windows Hello is reset (for example after a '
    "forgotten PIN), if Pure-Shell's data or your Windows user profile is "
    'deleted, and they do not move to another computer. They are not backed '
    'up and cannot be recovered or exported. Keep another way into your '
    'servers, such as a password or a second key.';

class KeysScreen extends StatefulWidget {
  const KeysScreen({
    super.key,
    required this.keyService,
    this.startCreating = false,
  });

  final KeyService keyService;

  /// Go straight into creating a key (from the welcome screen).
  final bool startCreating;

  @override
  State<KeysScreen> createState() => _KeysScreenState();
}

class _KeysScreenState extends State<KeysScreen> {
  List<SshKey>? _keys;
  final _levels = <String, SecurityLevel>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
    if (widget.startCreating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _generate();
      });
    }
  }

  Future<void> _reload() async {
    final keys = await widget.keyService.list();
    // Stored level, replaced by the live one where the two disagree.
    final levels = {
      for (final k in keys) k.id: await widget.keyService.displayLevel(k),
    };
    if (!mounted) return;
    setState(() {
      _keys = keys;
      _levels
        ..clear()
        ..addAll(levels);
    });
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _generate() async {
    final caps = await widget.keyService.capabilities();
    if (!mounted) return;
    if (!caps.secureLockScreen) {
      // Say what is wrong instead of surfacing a Keystore error.
      _snack(const KeystoreException(KeystoreErrorKind.noScreenLock).message);
      return;
    }
    if (!await widget.keyService.lossNoticeShown()) {
      if (!mounted) return;
      final understood = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Keys can be lost'),
          content: Text(windowsStub ? windowsKeyLossNotice : keyLossNotice),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('I understand'),
            ),
          ],
        ),
      );
      if (understood != true) return; // not acknowledged: ask again next time
      await widget.keyService.markLossNoticeShown();
    }
    if (!mounted) return;
    final result =
        await showDialog<({String name, String comment, KeyChoice choice})>(
          context: context,
          builder: (_) => const _NewKeyDialog(),
        );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final key = await widget.keyService.generate(
        name: result.name,
        comment: result.comment,
        choice: result.choice,
      );
      await _reload();
      if (!mounted) return;
      setState(
        () => _busy = false,
      ); // before any dialog, so nothing spins behind it
      if (key.isSoftware) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Software key'),
            content: Text(
              result.choice == KeyChoice.ed25519
                  ? (windowsStub
                        ? 'This is a software key, as you chose. It is made '
                              'by Pure-Shell and kept encrypted for your '
                              'Windows account (Windows data protection), not '
                              'by a TPM, and using it asks for no '
                              'confirmation.'
                        : 'This is a software key, as you chose. It is '
                              'protected by the Keystore and your fingerprint '
                              'or screen lock, but not by secure hardware.')
                  : windowsStub
                  ? 'Windows Hello is not set up, so this is a software key. '
                        'It is kept encrypted for your Windows '
                        'account (Windows data protection), not by a TPM, and '
                        'using it asks for no confirmation. Set up Windows '
                        'Hello and create a new key for a TPM key.'
                  : 'This phone reports no secure hardware for keys, so this '
                        'key is a software key: it is protected by the Keystore '
                        'and your fingerprint or screen lock, but not by secure '
                        'hardware.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else if (key.kind == KeyKind.helloRsa && mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Windows Hello key'),
            content: const Text(helloKeyNotice),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('I understand'),
              ),
            ],
          ),
        );
      }
    } on KeystoreException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = _keys;
    return Scaffold(
      appBar: AppBar(title: const Text('Keys')),
      floatingActionButton: FloatingActionButton(
        onPressed: _busy ? null : _generate,
        tooltip: 'Create key',
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(),
              )
            : const Icon(Icons.add),
      ),
      body: keys == null
          ? const SizedBox.shrink()
          : keys.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  windowsStub
                      ? 'No keys yet. Click + to create one. The private key '
                            'is made by Windows Hello, in the TPM where '
                            'available, and can never be exported.'
                      : 'No keys yet. Tap + to create one. The private key is '
                            'made in your phone\'s secure hardware where '
                            'available and can never be exported.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                for (final k in keys)
                  ListTile(
                    title: Text(k.name),
                    subtitle: Text(k.fingerprint, style: monoStyle),
                    trailing: SecurityBadge(sshKey: k, level: _levels[k.id]),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => KeyDetailScreen(
                            keyService: widget.keyService,
                            sshKey: k,
                          ),
                        ),
                      );
                      await _reload();
                    },
                  ),
              ],
            ),
    );
  }
}

class _NewKeyDialog extends StatefulWidget {
  const _NewKeyDialog();

  @override
  State<_NewKeyDialog> createState() => _NewKeyDialogState();
}

class _NewKeyDialogState extends State<_NewKeyDialog> {
  final _name = TextEditingController();
  final _comment = TextEditingController(text: defaultKeyComment);
  final _form = GlobalKey<FormState>();

  /// "Required" is only shown after Create was tapped with an empty name;
  /// from then on it follows what is typed.
  var _triedCreate = false;

  var _choice = KeyChoice.automatic;

  @override
  void dispose() {
    _name.dispose();
    _comment.dispose();
    super.dispose();
  }

  /// Windows Hello makes RSA-2048 only (that is Automatic there), so only
  /// Automatic and Ed25519 are real choices on Windows.
  List<KeyChoice> get _choicesHere => windowsStub
      ? const [KeyChoice.automatic, KeyChoice.ed25519]
      : const [
          KeyChoice.automatic,
          KeyChoice.ecdsaP256,
          KeyChoice.rsa3072,
          KeyChoice.rsa2048,
          KeyChoice.ed25519,
        ];

  String _choiceTitle(KeyChoice c) => switch (c) {
    KeyChoice.automatic => 'Automatic (recommended)',
    KeyChoice.ecdsaP256 => 'ECDSA P-256',
    KeyChoice.rsa3072 => 'RSA 3072',
    KeyChoice.rsa2048 => 'RSA 2048',
    KeyChoice.ed25519 => 'Ed25519 (software key)',
  };

  String _choiceHelp(KeyChoice c) => switch (c) {
    KeyChoice.automatic =>
      windowsStub
          ? 'Windows Hello RSA 2048, in the TPM where available.'
          : 'The strongest your phone offers: ECDSA P-256 in StrongBox, or '
                'in the TEE if there is no StrongBox.',
    KeyChoice.ecdsaP256 =>
      'Hardware key, small and fast, supported by current servers. This is '
          'what Automatic makes on a phone with secure hardware.',
    KeyChoice.rsa3072 =>
      'Hardware key for servers that need RSA. Kept in the TEE: StrongBox '
          'cannot hold this size. Can take a few seconds to create.',
    KeyChoice.rsa2048 =>
      'Hardware key for older servers that need RSA. In StrongBox when your '
          'phone has it, otherwise the TEE. Can take several seconds to '
          'create.',
    KeyChoice.ed25519 =>
      windowsStub
          ? 'For services that only accept Ed25519. A software key, kept '
                'encrypted for your Windows account, not in the TPM.'
          : 'For services that only accept Ed25519. A software key: '
                'protected by the Keystore and your fingerprint or screen '
                'lock, not by secure hardware.',
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // Scrolls when the keyboard leaves too little room, instead of
      // overflowing.
      scrollable: true,
      title: const Text('Create key'),
      content: Form(
        key: _form,
        autovalidateMode: _triedCreate
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrivateTextFormField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Name',
                helperText: windowsStub
                    ? 'Only shown on this computer'
                    : 'Only shown on this phone',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            PrivateTextFormField(
              controller: _comment,
              decoration: const InputDecoration(
                labelText: 'Comment (shown on servers)',
                helperText: 'Nothing personal is added unless you type it.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Advanced'),
              subtitle: Text(_choiceTitle(_choice)),
              children: [
                RadioGroup<KeyChoice>(
                  groupValue: _choice,
                  onChanged: (v) => setState(() => _choice = v ?? _choice),
                  child: Column(
                    children: [
                      for (final c in _choicesHere)
                        RadioListTile<KeyChoice>(
                          contentPadding: EdgeInsets.zero,
                          value: c,
                          title: Text(_choiceTitle(c)),
                          subtitle: Text(_choiceHelp(c)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            setState(() => _triedCreate = true);
            if (_form.currentState!.validate()) {
              Navigator.pop(context, (
                name: _name.text.trim(),
                comment: _comment.text,
                choice: _choice,
              ));
            }
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
