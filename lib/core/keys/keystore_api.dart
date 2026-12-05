// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform_support.dart';
import 'ssh_key.dart' show KeyKind;
import 'ssh_rsa_encoding.dart' show rsaBigIntFromBytes, rsaPublicKeyBlob;

/// Where a key actually lives, as reported by the Android Keystore.
enum SecurityLevel {
  strongBox,
  tee,
  software,

  /// Windows Hello key whose TPM backing was proven by attestation.
  tpm,

  /// Windows Hello key without proof of TPM backing (no TPM, or attestation
  /// unavailable): Hello still gates every use, but the key may be software.
  hello;

  static SecurityLevel parse(String? name) => switch (name) {
    'STRONGBOX' => SecurityLevel.strongBox,
    'TEE' => SecurityLevel.tee,
    'TPM' => SecurityLevel.tpm,
    'HELLO' => SecurityLevel.hello,
    _ => SecurityLevel.software,
  };

  String get label => switch (this) {
    SecurityLevel.strongBox => 'StrongBox',
    SecurityLevel.tee => 'TEE',
    SecurityLevel.software => 'Software',
    SecurityLevel.tpm => 'TPM + Hello',
    SecurityLevel.hello => 'Hello (no TPM proof)',
  };
}

enum KeystoreErrorKind {
  /// The user dismissed the prompt.
  cancelled,
  lockout,
  unavailable,
  noScreenLock,
  keyInvalid,
  busy,
  exists,

  /// The chosen key type cannot be made in secure hardware here.
  noHardware,
  failed,
}

class KeystoreException implements Exception {
  const KeystoreException(this.kind);

  final KeystoreErrorKind kind;

  static KeystoreException fromCode(String code) =>
      KeystoreException(switch (code) {
        'cancelled' => KeystoreErrorKind.cancelled,
        'lockout' => KeystoreErrorKind.lockout,
        'unavailable' => KeystoreErrorKind.unavailable,
        'no_screen_lock' => KeystoreErrorKind.noScreenLock,
        'key_invalid' => KeystoreErrorKind.keyInvalid,
        'busy' => KeystoreErrorKind.busy,
        'exists' => KeystoreErrorKind.exists,
        'no_hardware' => KeystoreErrorKind.noHardware,
        _ => KeystoreErrorKind.failed,
      });

  /// Fixed user-facing text; never includes platform error details.
  String get message => switch (kind) {
    KeystoreErrorKind.cancelled => 'Cancelled.',
    KeystoreErrorKind.lockout => 'Too many failed attempts. Try again later.',
    KeystoreErrorKind.unavailable =>
      windowsStub
          ? 'Windows Hello is not available.'
          : 'Fingerprint or screen lock is not available.',
    KeystoreErrorKind.noScreenLock => 'Set a screen lock to create keys.',
    KeystoreErrorKind.keyInvalid =>
      'This key is no longer usable. Delete it and create a new one.',
    KeystoreErrorKind.busy => 'Another prompt is already showing.',
    KeystoreErrorKind.exists => 'A key with this name already exists.',
    KeystoreErrorKind.noHardware =>
      windowsStub
          ? 'This key type is not available here. Use Automatic.'
          : 'This phone cannot keep this key type in secure hardware. Use '
                'Automatic or Ed25519.',
    KeystoreErrorKind.failed =>
      windowsStub
          ? 'The key operation failed. Your key is probably not lost: it is '
                'kept by Windows Hello. This can happen after a Windows '
                'update, when Windows Hello and the security chip stop '
                'working together. Restart your computer and try again.'
          : 'The key operation failed. Your key is probably not lost: it '
                "stays in the phone's secure hardware. This can happen after "
                'a system update, when the fingerprint sensor and the secure '
                'hardware stop working together. Restart your phone and try '
                'again.',
  };

  @override
  String toString() => 'KeystoreException(${kind.name})';
}

class KeystoreCapabilities {
  const KeystoreCapabilities({
    required this.secureLockScreen,
    required this.canAuthenticate,
    this.sdkInt = 0,
    this.hardwareKeys = true,
    this.authUnavailableReason,
  });

  /// Windows: why [canAuthenticate] is false (`remote` for a Remote Desktop
  /// session, `notConfigured`, ...). Null on Android and when available.
  final String? authUnavailableReason;

  /// [KeystoreApi.generateKey] can be tried. Always true on Android (where
  /// the Keystore itself reports SOFTWARE when there is no secure hardware);
  /// on Windows false when Windows Hello is not set up.
  final bool hardwareKeys;

  /// The phone has a PIN, pattern, password or biometric lock.
  final bool secureLockScreen;

  /// BIOMETRIC_STRONG or DEVICE_CREDENTIAL can be used right now.
  final bool canAuthenticate;

  /// Android API level. From 31 the Keystore reports a key's security level
  /// authoritatively (StrongBox / TEE / software); on 30 it cannot tell
  /// StrongBox from TEE after the fact.
  final int sdkInt;
}

/// Key types the platform keystore can make in secure hardware. Null (the
/// default) means the platform's own best choice: ECDSA P-256 on Android,
/// RSA-2048 on Windows Hello.
enum HardwareKeyType {
  ec256,

  /// Android: StrongBox first, then the TEE. Windows Hello: the only size.
  rsa2048,

  /// Android only, TEE only (StrongBox refuses it).
  rsa3072,
}

class GeneratedKey {
  const GeneratedKey({
    required this.level,
    required this.publicPoint,
    this.kind = KeyKind.hardwareEcdsa,
  });

  final SecurityLevel level;

  /// Android EC: uncompressed P-256 point, 0x04 || X || Y (65 bytes).
  /// RSA (Android or Windows Hello): the SSH `ssh-rsa` public key blob.
  final Uint8List publicPoint;

  final KeyKind kind;
}

/// The Keystore as the rest of the app sees it. There is deliberately no
/// method that returns private key material.
abstract class KeystoreApi {
  Future<KeystoreCapabilities> capabilities();

  /// Signing key in secure hardware, user authentication required for every
  /// use. [type] null = the platform's best choice (see [HardwareKeyType]).
  /// Throws [KeystoreException] (noHardware) for a type it cannot make.
  Future<GeneratedKey> generateKey(String alias, {HardwareKeyType? type});

  Future<SecurityLevel> securityLevel(String alias);

  Future<Uint8List> publicKey(String alias);

  /// Signs [data] (SHA-256 with ECDSA or RSASSA-PKCS1-v1_5, by the key's own
  /// type) after the user authenticates. Returns the DER-encoded ECDSA
  /// signature, or the raw RSA signature. Throws [KeystoreException] (kind cancelled if
  /// the user dismissed the prompt).
  Future<Uint8List> sign(
    String alias,
    Uint8List data, {
    String title = 'Use your key',
    String? subtitle,
  });

  Future<void> deleteKey(String alias);

  Future<List<String>> listKeys();

  /// AES-GCM key for the software-key fallback.
  Future<SecurityLevel> generateWrapKey(String alias);

  Future<({Uint8List iv, Uint8List data})> wrap(String alias, Uint8List data);

  Future<Uint8List> unwrap(String alias, Uint8List iv, Uint8List data);

  /// Biometric or device credential, no key involved (app lock).
  Future<void> authenticate({
    String title = 'Unlock Pure-Shell',
    String? subtitle,
  });

  /// Dismisses a prompt that is showing.
  Future<void> cancelPrompt();
}

/// Counts the system prompts (fingerprint / screen lock) currently showing.
/// The app lock ignores the app losing focus while one is up, otherwise every
/// key use would lock the app again.
class PromptTracker {
  PromptTracker._();

  static final active = ValueNotifier<int>(0);
}

class PlatformKeystore implements KeystoreApi {
  PlatformKeystore([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel('eu.pureshell.app/keystore');

  final MethodChannel _channel;

  /// Methods that put a system prompt on screen.
  static const _prompting = {'sign', 'wrap', 'unwrap', 'authenticate'};

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    final tracked = _prompting.contains(method);
    if (tracked) PromptTracker.active.value++;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw KeystoreException.fromCode(e.code);
    } finally {
      if (tracked) PromptTracker.active.value--;
    }
  }

  @override
  Future<KeystoreCapabilities> capabilities() async {
    final m = await _call<Map<Object?, Object?>>('capabilities');
    return KeystoreCapabilities(
      secureLockScreen: m?['secureLockScreen'] == true,
      canAuthenticate: m?['canAuthenticate'] == true,
      sdkInt: (m?['sdkInt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<GeneratedKey> generateKey(
    String alias, {
    HardwareKeyType? type,
  }) async {
    final m = await _call<Map<Object?, Object?>>('generateKey', {
      'alias': alias,
      'type': (type ?? HardwareKeyType.ec256).name,
    });
    final level = SecurityLevel.parse(m?['securityLevel'] as String?);
    if (type == HardwareKeyType.rsa2048 || type == HardwareKeyType.rsa3072) {
      return GeneratedKey(
        level: level,
        kind: KeyKind.hardwareRsa,
        publicPoint: rsaPublicKeyBlob(
          e: rsaBigIntFromBytes(m!['exponent'] as Uint8List),
          n: rsaBigIntFromBytes(m['modulus'] as Uint8List),
        ),
      );
    }
    return GeneratedKey(
      level: level,
      publicPoint: m?['publicKey'] as Uint8List,
    );
  }

  @override
  Future<SecurityLevel> securityLevel(String alias) async =>
      SecurityLevel.parse(
        await _call<String>('securityLevel', {'alias': alias}),
      );

  @override
  Future<Uint8List> publicKey(String alias) async =>
      (await _call<Uint8List>('publicKey', {'alias': alias}))!;

  @override
  Future<Uint8List> sign(
    String alias,
    Uint8List data, {
    String title = 'Use your key',
    String? subtitle,
  }) async => (await _call<Uint8List>('sign', {
    'alias': alias,
    'data': data,
    'title': title,
    'subtitle': subtitle,
  }))!;

  @override
  Future<void> deleteKey(String alias) =>
      _call<void>('deleteKey', {'alias': alias});

  @override
  Future<List<String>> listKeys() async =>
      ((await _call<List<Object?>>('listKeys')) ?? const []).cast<String>();

  @override
  Future<SecurityLevel> generateWrapKey(String alias) async {
    final m = await _call<Map<Object?, Object?>>('generateWrapKey', {
      'alias': alias,
    });
    return SecurityLevel.parse(m?['securityLevel'] as String?);
  }

  @override
  Future<({Uint8List iv, Uint8List data})> wrap(
    String alias,
    Uint8List data,
  ) async {
    final m = await _call<Map<Object?, Object?>>('wrap', {
      'alias': alias,
      'data': data,
    });
    return (iv: m!['iv'] as Uint8List, data: m['data'] as Uint8List);
  }

  @override
  Future<Uint8List> unwrap(String alias, Uint8List iv, Uint8List data) async =>
      (await _call<Uint8List>('unwrap', {
        'alias': alias,
        'iv': iv,
        'data': data,
      }))!;

  @override
  Future<void> authenticate({
    String title = 'Unlock Pure-Shell',
    String? subtitle,
  }) => _call<void>('authenticate', {'title': title, 'subtitle': subtitle});

  @override
  Future<void> cancelPrompt() => _call<void>('cancelPrompt');
}
