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

/// Asks before a trusted host key is removed. Shared by Edit host and the
/// Host keys screen, so both say the same thing. True when the user confirms.
Future<bool> confirmRemoveTrustedKey(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Remove trusted host key?'),
      content: const Text(
        'Only do this if you know why the server key changed, for example '
        'after a reinstall. The next connection will ask you to trust the '
        'key it presents.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: destructiveTextStyle(),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return ok == true;
}
