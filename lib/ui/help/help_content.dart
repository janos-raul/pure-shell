// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import '../../core/keys/ssh_ec_encoding.dart' show ecdsaP256Type;
import '../../core/keys/ssh_ed25519_encoding.dart' show ed25519Type;
import '../../core/keys/ssh_rsa_encoding.dart' show rsaKeyType;
import '../../core/platform_support.dart';

/// The in-app help: offline, short sections, plain language. Inline markup in
/// the texts: `code` is shown in monospace, **bold** in bold.
///
/// Every sentence here describes what the app really does; the tests tie the
/// key types and the button labels to the code.
sealed class HelpBlock {
  const HelpBlock();
}

/// A small heading inside a topic.
class HelpHeading extends HelpBlock {
  const HelpHeading(this.text);
  final String text;
}

class HelpText extends HelpBlock {
  const HelpText(this.text);
  final String text;
}

/// Numbered steps.
class HelpSteps extends HelpBlock {
  const HelpSteps(this.steps);
  final List<String> steps;
}

/// A command or line to copy, monospace.
class HelpCommand extends HelpBlock {
  const HelpCommand(this.command);
  final String command;
}

class HelpTopic {
  const HelpTopic(this.id, this.title, this.summary, this.blocks);

  final String id;
  final String title;

  /// One line shown in the topic list.
  final String summary;
  final List<HelpBlock> blocks;
}

const helpAddKey = 'add-key';
const helpFirstConnect = 'first-connect';

/// The Sandbox test server's host key (ED25519), as shown on
/// pure-shell.eu/sandbox. Shown in Help so people can compare it on the first
/// connection.
const sandboxHostFingerprint =
    'SHA256:w7eazsZJSDUIJe9Uc4ZHQwObHy35liw5+RuOfbbCIWs';

/// The same text on both platforms: it describes the SSH library, not the
/// platform. Backed by dartssh2 4.3.0 (default key exchange list, checked
/// against a live OpenSSH 10.2 server on 2026-12-05).
const _encryptionTopic = HelpTopic(
  'encryption',
  'How the connection is encrypted',
  'Post-quantum key exchange, and what it protects',
  [
    HelpText(
      'Every session is encrypted with SSH. When Pure-Shell connects it '
      'offers the server a list of key exchange methods, the step where the '
      'two sides agree on the secret that protects the session. The first '
      'choice is a post-quantum hybrid, **mlkem768x25519-sha256**: ML-KEM-768 '
      '(the NIST post-quantum standard) combined with X25519.',
    ),
    HelpHeading('Why it matters'),
    HelpText(
      'Someone could record encrypted traffic today and try to break it '
      'years from now with a quantum computer. A hybrid exchange keeps the '
      'session safe against that, and is still as strong as X25519 alone if '
      'a flaw were ever found in the newer part.',
    ),
    HelpHeading('When it is used'),
    HelpText(
      'It is used when the server supports it, which OpenSSH does by default '
      'from version 10.0. Older servers do not, so the connection falls back '
      'automatically to the next method on the list (curve25519 first). '
      'Nothing to set up and no difference in how you connect. Pure-Shell '
      'does not show which method a session ended up using.',
    ),
    HelpHeading('What it does not change'),
    HelpText(
      'Your keys and the host key check work as before. Very old servers '
      'that only offer outdated algorithms (SHA-1 key exchange, 1024-bit '
      'Diffie-Hellman) cannot connect, because Pure-Shell does not offer '
      'them.',
    ),
  ],
);

/// Android: the key types of the Create key dialog (Advanced). Facts checked
/// on a Motorola edge 50 neo (Android 16): ECDSA P-256 and RSA 2048 reach
/// StrongBox, RSA 3072 only the TEE; Ed25519 is not available in hardware.
const _keyTypesAndroid = HelpTopic(
  'key-types',
  'Key types: which one to choose',
  'Automatic is right for most people; when to pick another',
  [
    HelpText(
      'When you create a key, **Automatic** is selected. Leave it there unless '
      'a server or service tells you it needs a different kind of key. The '
      'other types are under **Advanced** in the Create key dialog.',
    ),
    HelpHeading('Automatic (recommended)'),
    HelpText(
      'The strongest your phone offers: an ECDSA P-256 key made inside the '
      'secure hardware. If your phone has StrongBox the key lives there, '
      'otherwise in the TEE. Many phones only have the TEE. That is normal and '
      'still hardware protection (see "StrongBox, TEE, software").',
    ),
    HelpHeading('ECDSA P-256'),
    HelpText(
      'The same key as Automatic, chosen on purpose. Small, fast and '
      'supported by current servers.',
    ),
    HelpHeading('RSA 3072 and RSA 2048'),
    HelpText(
      'Only if a server or service needs an RSA key, which some older ones '
      'do. These are hardware keys too: made inside the secure hardware and '
      'never exported. **RSA 3072** is kept in the TEE, because StrongBox '
      'cannot hold that size. **RSA 2048** goes into StrongBox when your phone '
      'has it, otherwise the TEE. Creating an RSA key can take several '
      'seconds. RSA 3072 and P-256 give about the same strength; RSA 2048 is '
      'a little lower but still widely accepted.',
    ),
    HelpHeading('Ed25519 (software key)'),
    HelpText(
      'Only if a service accepts nothing else. Pure-Shell cannot keep an '
      'Ed25519 key in secure hardware, so this is a software key: it is '
      'protected by the Keystore and your fingerprint or screen lock, but not '
      'by secure hardware, and it exists in the phone\'s memory for a moment '
      'while you connect. It is labelled **Software**. Keep a second key or a '
      'password as a spare.',
    ),
    HelpHeading('Good to know'),
    HelpText(
      'If you pick a hardware type your phone cannot keep in secure hardware, '
      'you get a message instead of a weaker key. A key\'s type cannot be '
      'changed later: create a new key, add its public key to the server, and '
      'delete the old key when you no longer need it.',
    ),
  ],
);

/// Windows: Windows Hello makes RSA-2048 only, so there are two choices.
const _keyTypesWindows = HelpTopic(
  'key-types',
  'Key types: which one to choose',
  'Automatic is right for most people; when to pick another',
  [
    HelpText(
      'When you create a key, **Automatic** is selected. Leave it there unless '
      'a service tells you it needs a different kind of key. The other choice '
      'is under **Advanced** in the Create key dialog.',
    ),
    HelpHeading('Automatic (recommended)'),
    HelpText(
      'A Windows Hello key, RSA 2048, made by Windows in the TPM where your '
      'computer has one. Every use asks for Windows Hello and the key cannot '
      'be exported (see "TPM + Hello, Hello, software").',
    ),
    HelpHeading('Ed25519 (software key)'),
    HelpText(
      'Only if a service accepts nothing else. A software key made by '
      'Pure-Shell and kept encrypted for your Windows account (Windows data '
      'protection), not in the TPM. Using it asks for no confirmation. It is '
      'labelled **Software**. Keep a second key or a password as a spare.',
    ),
    HelpHeading('Why not more types?'),
    HelpText(
      'Windows Hello makes RSA 2048 keys only, so other hardware key types '
      'are not offered on Windows. A key\'s type cannot be changed later: '
      'create a new key, add its public key to the server, and delete the old '
      'key when you no longer need it.',
    ),
  ],
);

/// The help for the platform the app runs on.
List<HelpTopic> get helpTopics =>
    windowsStub ? _windowsHelpTopics : _androidHelpTopics;

final List<HelpTopic> _androidHelpTopics = [
  HelpTopic(
    helpAddKey,
    'Adding a key to a server',
    'The authorized_keys line, and the from= restriction',
    [
      const HelpText(
        'Pure-Shell makes your key inside the phone. The private part never '
        'leaves it; the server only needs the public part.',
      ),
      HelpSteps([
        'Open Keys, tap your key, then tap Copy. This copies one line, the '
            '`authorized_keys` line. It starts with `$ecdsaP256Type`, or with '
            '`$ed25519Type` for a software key on a phone without secure '
            'hardware.',
        'On the server, log in as the user Pure-Shell will log in as. Add that '
            'line as a new line at the end of `~/.ssh/authorized_keys`.',
        'Make sure the permissions are strict, or the server ignores the file:',
      ]),
      const HelpCommand(
        'mkdir -p ~/.ssh && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys',
      ),
      const HelpText(
        'Then edit the host in Pure-Shell, set Login to Key and choose the key.',
      ),
      const HelpText(
        'The fingerprint shown under the key (`SHA256:...`) is only a short '
        'name to recognise the key, for example in `ssh-keygen -lf` or in the '
        "server's log. The server needs the whole line, not the fingerprint.",
      ),
      const HelpHeading('Limiting where a key can be used'),
      const HelpText(
        'You can write `from=` in front of the key on its line to say where '
        'it may log in from, for example:',
      ),
      HelpCommand('from="192.168.1.0/24" $ecdsaP256Type AAAA... pure-shell'),
      const HelpText(
        "On your home Wi-Fi the server sees your phone's address on the local "
        'network (for example 192.168.1.23), so a local subnet like this '
        'works there. On mobile data or another Wi-Fi the server sees a '
        'different address and rejects the key.',
      ),
      const HelpHeading('If the server rejects the key'),
      const HelpText(
        "Check that the line is in the right user's file and is one single "
        'line (not broken in two), that any `from=` matches, that the '
        "permissions are as above, and read the server's log for the exact "
        'reason, for example `journalctl -u ssh` or `/var/log/auth.log`.',
      ),
    ],
  ),
  const HelpTopic(
    helpFirstConnect,
    'The first connection and host keys',
    'The fingerprint prompt, and why a changed key blocks',
    [
      HelpText(
        'The first time you connect to a server, it presents its host key. '
        'Pure-Shell shows the key type and its fingerprint and asks whether to '
        "trust it. Compare the fingerprint with the server's, using the "
        'command shown in the prompt, for example:',
      ),
      HelpCommand('ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub'),
      HelpText(
        'If they match, tap Trust. Pure-Shell remembers the key for that host '
        'and port. Cancel stores nothing. The server only waits a limited '
        'time for you to decide and then closes the connection; if that '
        'happens, just connect again.',
      ),
      HelpHeading('When the key changes'),
      HelpText(
        'Every later connection must present the same key. If it differs, '
        'Pure-Shell blocks the connection and shows both fingerprints. Nothing '
        'is sent to the server: no password and no key signature. There is '
        'only Back, and no "continue anyway" button, because that is the '
        'button an attacker relies on.',
      ),
      HelpText(
        "A changed key means either the server's keys were replaced (for "
        'example it was reinstalled) or someone is intercepting the '
        'connection. If you are sure the change is legitimate, check the new '
        'fingerprint on the server itself or with its administrator. Then '
        'open Edit host (or Host keys in the menu), tap Remove trusted key, and connect again to go '
        'through the first-connection prompt.',
      ),
    ],
  ),
  const HelpTopic(
    'input',
    'Direct and Composing input',
    'How the keyboard talks to the terminal',
    [
      HelpText('You can change this in Settings, under Terminal, Input mode.'),
      HelpText(
        '**Direct** (the default) sends every character as soon as you type '
        'it. It works with every keyboard. In this mode the keyboard cannot '
        'do swipe typing or suggestions; use the command box for those.',
      ),
      HelpText(
        '**Composing** lets the keyboard keep a word until it is finished. '
        'It is needed for Chinese, Japanese and Korean input.',
      ),
    ],
  ),
  const HelpTopic(
    'command-box',
    'The command box',
    'Type a whole line with swipe and suggestions',
    [
      HelpText(
        'Tap the key with the pencil icon in the row above the keyboard to open '
        'the command box. It is an ordinary text field: swipe typing, suggestions and '
        'editing work. Autocorrect and automatic capital letters are off, so '
        'your command is sent exactly as typed.',
      ),
      HelpText(
        'Send (or Enter at the end of the text) sends the line followed by '
        'Enter and closes the box. Turn on Keep open to leave it open.',
      ),
      HelpText(
        'Text with several lines is sent as a paste without a final Enter, so '
        'you can look at it in the terminal and press Enter yourself.',
      ),
      HelpText(
        'While the box is open the keys in the row act on the box: the '
        'arrows move the cursor, Esc closes it and clears it, Tab and Ctrl '
        'are off.',
      ),
      HelpText(
        'Nothing typed in the box is stored, logged or kept as history, and '
        'the keyboard is asked not to learn from it. The box closes and its '
        'text is cleared when the app is locked or goes to the background, '
        'and when the session ends.',
      ),
      HelpHeading('SwiftKey capitalizes the first letter'),
      HelpText(
        'SwiftKey capitalizes the first letter in the command box regardless '
        "of the app's settings. Turn off Auto-capitalization in SwiftKey's "
        'Typing settings, or type directly in the terminal (Direct mode).',
      ),
    ],
  ),
  const HelpTopic(
    'copy-paste',
    'Copy and paste',
    'Long-press the terminal, or use the Paste key',
    [
      HelpText(
        'Long-press the terminal to select a word and open a menu: Paste '
        'always, and Copy and Select all when something is selected. There '
        'is also a Paste key in the row above the keyboard; while the '
        'command box is open it pastes into the box.',
      ),
      HelpText(
        'Pasted text goes to the server as one paste. Programs that support '
        'bracketed paste (most shells and editors) receive it as a block and '
        'never run it line by line. If the running program did not ask for '
        'that and the text has several lines, Pure-Shell asks first, because '
        'each line would run as it is entered.',
      ),
      HelpText(
        'Control characters are removed from pasted text (Escape included, '
        'so pasted text cannot end the paste early), except tabs and line '
        'breaks.',
      ),
      HelpText(
        'Pure-Shell reads the clipboard only when you tap Paste, never in the '
        'background. On Android 13 and later, text you copy from the '
        "terminal is marked sensitive so the system's clipboard preview does "
        'not show it; older versions do a normal copy. Copy and paste are '
        'off while the app is locked or in the background. Nothing pasted or '
        'copied is logged.',
      ),
    ],
  ),
  const HelpTopic(
    'search',
    'Search the output',
    'Find text in the scrollback with the magnifier',
    [
      HelpText(
        'Tap the magnifier in the top bar (in landscape, tap the top edge of '
        'the screen first) and type. Every place the text occurs in the '
        'output is highlighted and the counter shows which one you are on. It '
        'starts at the newest. The arrows go to the previous (older) and next '
        '(newer) match, and the search key on the keyboard goes to the next '
        'one. Capital letters do not matter.',
      ),
      HelpText(
        'It searches the output the terminal keeps (the last 10,000 lines). '
        'Text that the screen wrapped onto several lines is found as one '
        'line. Full-screen programs such as vim or less have no scrollback of '
        'their own, so there it finds only what is on the screen.',
      ),
      HelpText(
        'Close it with the X or Back. What you type is not saved, logged or '
        'sent anywhere: the search only reads the text already on your '
        'device.',
      ),
    ],
  ),
  const HelpTopic(
    'keep-alive',
    'Keeping sessions alive',
    'The notification, and what ends a session',
    [
      HelpText(
        'Android cuts off the network of an app a few seconds after you '
        'leave it, which would end your SSH sessions. While you are '
        'connected, Pure-Shell therefore runs a small background service with '
        'a notification that shows only how many sessions are active (for '
        'example "2 active sessions"): never hostnames, usernames or '
        'terminal content. The notification has a Disconnect all button.',
      ),
      HelpText(
        'The first time you connect, Pure-Shell explains this and Android '
        'asks to allow notifications. If you say no, sessions are still kept '
        'alive; you just do not see the notification.',
      ),
      HelpText(
        'You can turn it off in Settings, under Connection, Keep sessions '
        'alive. Then Android ends your sessions shortly after you leave the '
        'app.',
      ),
      HelpText(
        'Closing the app (Back from the host list, or swiping it away in the '
        'recent apps) ends your sessions. They also end when the server '
        'closes the connection, when the network drops or when the phone '
        'restarts. Pure-Shell pings idle sessions every 30 seconds and '
        'treats a connection that stops answering as lost after roughly a '
        'minute.',
      ),
    ],
  ),
  const HelpTopic(
    'snippets',
    'Snippets (saved commands)',
    'Keep the commands you use often, insert or run them with one tap',
    [
      HelpText(
        'A snippet is a command, or several lines, that you save once and use '
        'again on any session. Give it a name, and choose when it is tapped:',
      ),
      HelpSteps([
        '**Insert** puts the text in the command box, so you can change it '
            'and send it yourself.',
        '**Run** sends the text and presses Enter. Several lines are sent as '
            'one paste (bracketed paste when the program asked for it), so the '
            'shell reads them all before running.',
      ]),
      HelpText(
        'A snippet is either for every host or only for one host. In the list, '
        'the snippets of the host you are connected to come first, then the '
        'ones for every host.',
      ),
      HelpHeading('Ask before running'),
      HelpText(
        'A run snippet can show its text and ask first. It starts on for '
        'snippets with several lines and off for one-line snippets; you can '
        'change it.',
      ),
      HelpHeading('Open the list'),
      HelpText(
        'Tap the Snippets key (bookmarks icon) in the row of extra keys, or '
        'the same icon in the top bar. In landscape the top bar is hidden: '
        'tap the top edge of the screen to show it, then the icon.',
      ),
      HelpHeading('Add, edit, reorder'),
      HelpText(
        'Choose Manage snippets in the list, or Snippets in the menu of the '
        'host list (snippets for every host), or in a host\'s settings '
        '(snippets for that host). Drag the handle on the right to reorder.',
      ),
      HelpHeading('No secrets'),
      HelpText(
        'Do not put passwords or other secrets in snippets. They are plain '
        'text in the app, and a run snippet sends them as typed. When the '
        'session has ended, snippets cannot be inserted or run.',
      ),
    ],
  ),
  const HelpTopic(
    'tmux',
    'Long-running jobs: tmux',
    'Keep a job running when the connection drops',
    [
      HelpText(
        'A session lasts only as long as its connection. For a job that must '
        'survive a dropped connection, start it inside tmux on the server:',
      ),
      HelpCommand('tmux new -s work'),
      HelpText('If the connection is lost, connect again and reattach:'),
      HelpCommand('tmux attach -t work'),
      HelpText(
        'To leave a job running on purpose, tap Ctrl, then press b, then d. '
        '(Ctrl stays active for the next key you press.)',
      ),
    ],
  ),
  const HelpTopic(
    'sandbox',
    'Try the test server (Sandbox)',
    'A free throwaway Linux server to try Pure-Shell',
    [
      HelpText(
        'The Sandbox is a free test Linux server, so you can try Pure-Shell '
        'without a server of your own. Sessions are recorded and kept up to '
        '14 days, and they end after 30 minutes. '
        'Details: `pure-shell.eu/sandbox`',
      ),
      HelpHeading('How to connect'),
      HelpSteps([
        'Open Keys and create a new key. Name it **Sandbox**. Use it only '
            'for the Sandbox, not your real key.',
        'Add a host: hostname `sandbox.pure-shell.eu`, port `2222`, any '
            'username (for example `user`), and log in with the Sandbox key.',
        'On the first connection, compare the fingerprint the server shows '
            'with the one below before you tap Trust.',
      ]),
      HelpCommand(sandboxHostFingerprint),
      HelpHeading('If the key is rejected'),
      HelpText(
        'The Sandbox allows only one session per network. If another device '
        'on the same Wi-Fi has a session open, close it and try again. Many '
        'attempts in a short time also cause a short block: wait a few '
        'seconds and try again.',
      ),
    ],
  ),
  HelpTopic(
    'key-protection',
    'StrongBox, TEE, software',
    'Where a key lives, and what the label on it means',
    [
      const HelpText(
        'Every key shows a label saying where its private part is kept. '
        'Pure-Shell picks the best place your phone has, in this order, and '
        'you do not have to choose.',
      ),
      const HelpHeading('StrongBox'),
      const HelpText(
        'A separate security chip with its own processor and memory, built '
        'for keeping secrets. The strongest place. Only some phones have it, '
        'mostly newer and higher-end models.',
      ),
      const HelpHeading('TEE'),
      const HelpText(
        'A Trusted Execution Environment: a protected area of the phone\'s '
        'main processor that the Android system itself cannot look into. '
        'Most phones have it. It is still hardware protection.',
      ),
      const HelpText(
        'With StrongBox and TEE the private key is made inside the hardware '
        'and never leaves it. Not even Pure-Shell can read it, it can only '
        'ask the hardware to sign. A copied backup or a stolen app file '
        'contains nothing usable. These keys are `$ecdsaP256Type` keys.',
      ),
      const HelpHeading('Software key'),
      const HelpText(
        'Used only when the phone has no secure hardware at all. The key '
        'is made by the app (`$ed25519Type`) and kept encrypted, with a '
        'protection key that needs your screen lock or fingerprint every '
        'time. It is weaker: while you connect, the key exists in the '
        "phone's memory for a moment. That is why this label is shown in "
        'amber.',
      ),
      const HelpHeading('Which one do I have?'),
      const HelpText(
        'Open Keys: the label is on the right of each key. Either hardware '
        'level is fine for daily use; StrongBox is simply the more '
        'protected of the two. On a software key, think about using a '
        'second key or a password as a spare.',
      ),
      const HelpText(
        'In all cases using the key asks for your screen lock or '
        'fingerprint, so someone who picks up an unlocked app still cannot '
        'log in to your servers.',
      ),
    ],
  ),
  _keyTypesAndroid,
  _encryptionTopic,
  const HelpTopic(
    'keys-lost',
    'Keys can be lost',
    'When your key is gone, and what to do about it',
    [
      HelpText(
        "Keys live in the phone's Keystore. They are not backed up and "
        'cannot be exported. They are destroyed if you uninstall Pure-Shell, '
        'clear its data, or reinstall it signed with a different key (for '
        'example a build from another source). Android also deletes keys '
        "like these if you remove the phone's screen lock.",
      ),
      HelpText(
        'Keep another way into your servers, such as a password or a second '
        'key.',
      ),
    ],
  ),
];

/// The Windows build's help: the same topics where nothing differs, Windows
/// wording and behaviour where it does (keyboard, mouse, Windows Hello).
final List<HelpTopic> _windowsHelpTopics = [
  HelpTopic(
    helpAddKey,
    'Adding a key to a server',
    'The authorized_keys line, and the from= restriction',
    [
      const HelpText(
        'Pure-Shell makes your key with Windows Hello. The private part never '
        'leaves Windows (the TPM, where this computer has one); the server '
        'only needs the public part.',
      ),
      HelpSteps([
        'Open Keys, click your key, then click Copy. This copies one line, '
            'the `authorized_keys` line. It starts with `$rsaKeyType`, or with '
            '`$ed25519Type` for a software key (when Windows Hello is not set '
            'up).',
        'On the server, log in as the user Pure-Shell will log in as. Add that '
            'line as a new line at the end of `~/.ssh/authorized_keys`.',
        'Make sure the permissions are strict, or the server ignores the file:',
      ]),
      const HelpCommand(
        'mkdir -p ~/.ssh && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys',
      ),
      const HelpText(
        'Then edit the host in Pure-Shell, set Login to Key and choose the key.',
      ),
      const HelpText(
        'Windows Hello keys sign with `rsa-sha2-256`. Any OpenSSH from the '
        'last ten years accepts that; very old servers that only know SHA-1 '
        '`ssh-rsa` signatures do not.',
      ),
      const HelpText(
        'The fingerprint shown under the key (`SHA256:...`) is only a short '
        'name to recognise the key, for example in `ssh-keygen -lf` or in the '
        "server's log. The server needs the whole line, not the fingerprint.",
      ),
      const HelpHeading('Limiting where a key can be used'),
      const HelpText(
        'You can write `from=` in front of the key on its line to say where '
        'it may log in from, for example:',
      ),
      HelpCommand('from="192.168.1.0/24" $rsaKeyType AAAA... pure-shell'),
      const HelpText(
        "On your home network the server sees this computer's address on the "
        'local network (for example 192.168.1.23), so a local subnet like this '
        'works there. From another network the server sees a different '
        'address and rejects the key.',
      ),
      const HelpHeading('If the server rejects the key'),
      const HelpText(
        "Check that the line is in the right user's file and is one single "
        'line (not broken in two), that any `from=` matches, that the '
        "permissions are as above, and read the server's log for the exact "
        'reason, for example `journalctl -u ssh` or `/var/log/auth.log`.',
      ),
    ],
  ),
  const HelpTopic(
    helpFirstConnect,
    'The first connection and host keys',
    'The fingerprint prompt, and why a changed key blocks',
    [
      HelpText(
        'The first time you connect to a server, it presents its host key. '
        'Pure-Shell shows the key type and its fingerprint and asks whether to '
        "trust it. Compare the fingerprint with the server's, using the "
        'command shown in the prompt, for example:',
      ),
      HelpCommand('ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub'),
      HelpText(
        'If they match, click Trust. Pure-Shell remembers the key for that '
        'host and port. Cancel stores nothing. The server only waits a limited '
        'time for you to decide and then closes the connection; if that '
        'happens, just connect again.',
      ),
      HelpHeading('When the key changes'),
      HelpText(
        'Every later connection must present the same key. If it differs, '
        'Pure-Shell blocks the connection and shows both fingerprints. Nothing '
        'is sent to the server: no password and no key signature. There is '
        'only Back, and no "continue anyway" button, because that is the '
        'button an attacker relies on.',
      ),
      HelpText(
        "A changed key means either the server's keys were replaced (for "
        'example it was reinstalled) or someone is intercepting the '
        'connection. If you are sure the change is legitimate, check the new '
        'fingerprint on the server itself or with its administrator. Then '
        'open Edit host (or Host keys in the menu), click Remove trusted key, and connect again to go '
        'through the first-connection prompt.',
      ),
    ],
  ),
  const HelpTopic(
    'keyboard',
    'Keyboard and shortcuts',
    'Every Ctrl and Alt key goes to the server',
    [
      HelpText(
        'Every key goes to the program on the server, including Ctrl and Alt '
        'combinations: Ctrl+A and Ctrl+E in the shell, Ctrl+C to interrupt, '
        'Ctrl+V, Alt+B and Alt+F, and the prefix keys of tmux and screen. '
        'Pure-Shell itself only uses these:',
      ),
      HelpSteps([
        '**Ctrl+Shift+C** copies the selection.',
        '**Ctrl+Shift+V** (or **Shift+Insert**) pastes.',
        '**Ctrl+Shift+S** opens your snippets (saved commands). Plain Ctrl+S '
            'still goes to the server.',
        '**Ctrl+=** and **Ctrl+-** make the text bigger and smaller, '
            '**Ctrl+0** goes back to the normal size. The size is remembered.',
      ]),
      HelpText(
        'Input methods for other languages and the emoji panel (Windows key + '
        'period) type straight into the terminal.',
      ),
      HelpText(
        'The row of extra keys (Esc, Tab, Ctrl, arrows, Paste, the command box '
        'and Snippets) is off on Windows; turn it on in Settings, under '
        'Terminal, Extra keys row.',
      ),
    ],
  ),
  const HelpTopic(
    'copy-paste',
    'Copy and paste',
    'Select with the mouse, right-click for the menu',
    [
      HelpText(
        'Drag with the mouse to select text; the mouse wheel scrolls back '
        'through the output. Right-click opens a menu: Copy (when something '
        'is selected), Paste, Select all and Clear selection. The keyboard '
        'shortcuts are Ctrl+Shift+C and Ctrl+Shift+V.',
      ),
      HelpText(
        'Pasted text goes to the server as one paste. Programs that support '
        'bracketed paste (most shells and editors) receive it as a block and '
        'never run it line by line. If the running program did not ask for '
        'that and the text has several lines, Pure-Shell asks first, because '
        'each line would run as it is entered.',
      ),
      HelpText(
        'Control characters are removed from pasted text (Escape included, '
        'so pasted text cannot end the paste early), except tabs and line '
        'breaks.',
      ),
      HelpText(
        'Pure-Shell reads the clipboard only when you paste, never in the '
        'background. Text you copy is a normal Windows copy, so it can show '
        'up in the clipboard history (Windows key + V) if you use it. Nothing '
        'pasted or copied is logged.',
      ),
    ],
  ),
  const HelpTopic(
    'search',
    'Search the output',
    'Ctrl+Shift+F finds text in the scrollback',
    [
      HelpText(
        'Click the magnifier in the top bar or press Ctrl+Shift+F, and type. '
        'Every place the text occurs in the output is highlighted and the '
        'counter shows which one you are on. It starts at the newest. The '
        'arrows go to the previous (older) and next (newer) match, and Enter '
        'goes to the next one. Capital letters do not matter. Plain Ctrl+F '
        'still goes to the shell (forward-char in most shells).',
      ),
      HelpText(
        'It searches the output the terminal keeps (the last 10,000 lines). '
        'Text that the window wrapped onto several lines is found as one '
        'line. Full-screen programs such as vim or less have no scrollback of '
        'their own, so there it finds only what is on the screen.',
      ),
      HelpText(
        'Close it with the X or Esc. What you type is not saved, logged or '
        'sent anywhere: the search only reads the text already on your '
        'computer.',
      ),
    ],
  ),
  const HelpTopic(
    'sessions',
    'When a session ends',
    'Closing the window, lost connections',
    [
      HelpText(
        'A session lasts as long as Pure-Shell is open and the connection '
        'holds. Closing the window ends your sessions. They also end when the '
        'server closes the connection, when the network drops, or when the '
        'computer goes to sleep. Pure-Shell pings idle sessions every 30 '
        'seconds and treats a connection that stops answering as lost after '
        'roughly a minute.',
      ),
    ],
  ),
  const HelpTopic(
    'snippets',
    'Snippets (saved commands)',
    'Keep the commands you use often, insert or run them with one click',
    [
      HelpText(
        'A snippet is a command, or several lines, that you save once and use '
        'again on any session. Give it a name, and choose when it is clicked:',
      ),
      HelpSteps([
        '**Insert** puts the text in the command box, so you can change it '
            'and send it yourself.',
        '**Run** sends the text and presses Enter. Several lines are sent as '
            'one paste (bracketed paste when the program asked for it), so the '
            'shell reads them all before running.',
      ]),
      HelpText(
        'A snippet is either for every host or only for one host. In the list, '
        'the snippets of the host you are connected to come first, then the '
        'ones for every host.',
      ),
      HelpHeading('Ask before running'),
      HelpText(
        'A run snippet can show its text and ask first. It starts on for '
        'snippets with several lines and off for one-line snippets; you can '
        'change it.',
      ),
      HelpHeading('Open the list'),
      HelpText(
        'Click the bookmarks icon in the top bar, or the Snippets key in the '
        'row of extra keys if you turned it on, or press Ctrl+Shift+S in the '
        'terminal.',
      ),
      HelpHeading('Add, edit, reorder'),
      HelpText(
        'Choose Manage snippets in the list, or Snippets in the menu of the '
        'host list (snippets for every host), or in a host\'s settings '
        '(snippets for that host). Drag the handle on the right to reorder.',
      ),
      HelpHeading('No secrets'),
      HelpText(
        'Do not put passwords or other secrets in snippets. They are plain '
        'text in the app, and a run snippet sends them as typed. When the '
        'session has ended, snippets cannot be inserted or run.',
      ),
    ],
  ),
  const HelpTopic(
    'tmux',
    'Long-running jobs: tmux',
    'Keep a job running when the connection drops',
    [
      HelpText(
        'A session lasts only as long as its connection. For a job that must '
        'survive a dropped connection, start it inside tmux on the server:',
      ),
      HelpCommand('tmux new -s work'),
      HelpText('If the connection is lost, connect again and reattach:'),
      HelpCommand('tmux attach -t work'),
      HelpText('To leave a job running on purpose, press Ctrl+B, then d.'),
    ],
  ),
  const HelpTopic(
    'sandbox',
    'Try the test server (Sandbox)',
    'A free throwaway Linux server to try Pure-Shell',
    [
      HelpText(
        'The Sandbox is a free test Linux server, so you can try Pure-Shell '
        'without a server of your own. Sessions are recorded and kept up to '
        '14 days, and they end after 30 minutes. '
        'Details: `pure-shell.eu/sandbox`',
      ),
      HelpHeading('How to connect'),
      HelpSteps([
        'Open Keys and create a new key. Name it **Sandbox**. Use it only '
            'for the Sandbox, not your real key. Windows asks for your Hello '
            'PIN, fingerprint or face when the key is used.',
        'Add a host: hostname `sandbox.pure-shell.eu`, port `2222`, any '
            'username (for example `user`), and log in with the Sandbox key.',
        'On the first connection, compare the fingerprint the server shows '
            'with the one below before you click Trust.',
      ]),
      HelpCommand(sandboxHostFingerprint),
      HelpHeading('If the key is rejected'),
      HelpText(
        'The Sandbox allows only one session per network. If another device '
        'on the same network has a session open, close it and try again. '
        'Many attempts in a short time also cause a short block: wait a few '
        'seconds and try again.',
      ),
    ],
  ),
  HelpTopic(
    'key-protection',
    'TPM + Hello, Hello, software',
    'Where a key lives, and what the label on it means',
    [
      const HelpText(
        'Every key shows a label saying where its private part is kept. '
        'Pure-Shell uses Windows Hello whenever it is set up; you do not have '
        'to choose.',
      ),
      const HelpHeading('TPM + Hello'),
      HelpText(
        "The key is made inside this computer's TPM, a security chip built "
        'for keeping secrets, and Windows proved that when the key was made. '
        'The private key never leaves the TPM; not even Pure-Shell can read '
        'it, it can only ask Windows to sign. Every use asks for your Windows '
        'Hello PIN, fingerprint or face. These are `$rsaKeyType` keys.',
      ),
      const HelpHeading('Hello (no TPM proof)'),
      const HelpText(
        'A Windows Hello key on a computer where Windows could not prove that '
        'it is in a TPM, usually because there is none. Every use still asks '
        'for Windows Hello, but the key may be protected by software only. '
        'That is why this label is amber.',
      ),
      const HelpHeading('Software key'),
      HelpText(
        'Used only when Windows Hello is not set up. The key is made by the '
        'app (`$ed25519Type`) and kept encrypted for your Windows account. '
        'Using it asks for no confirmation. Set up '
        'Windows Hello (Settings, Accounts, Sign-in options) and create a new '
        'key to get a TPM key.',
      ),
    ],
  ),
  _keyTypesWindows,
  _encryptionTopic,
  const HelpTopic(
    'keys-lost',
    'Keys can be lost',
    'When your key is gone, and what to do about it',
    [
      HelpText(
        'A Windows Hello key is tied to your Windows Hello PIN on this '
        'computer. If Windows Hello is reset (for example after a forgotten '
        'PIN), the key is permanently lost. Keys are not backed up, cannot be '
        "exported and do not move to another computer; they are also gone if "
        "Pure-Shell's data or your Windows user profile is deleted.",
      ),
      HelpText(
        'Keep another way into your servers, such as a password or a second '
        'key.',
      ),
    ],
  ),
];
HelpTopic? helpTopicById(String id) {
  for (final t in helpTopics) {
    if (t.id == id) return t;
  }
  return null;
}
