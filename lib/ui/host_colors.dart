// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:material_ui/material_ui.dart';

/// One of the fixed host colours.
class HostColor {
  const HostColor(this.id, this.name, this.color);

  /// What is stored in the host record. Never rename one.
  final String id;

  /// What the user (and a screen reader) is told.
  final String name;
  final Color color;
}

/// The colours a host can be labelled with. They are only a label to tell
/// hosts apart: a stripe and the host name, on the black background, never a
/// fill and never the terminal background.
///
/// Chosen to stay clear of the three reserved colours: red (errors), amber
/// (warnings) and the green accent. `test/host_colors_test.dart` checks that.
const hostColors = <HostColor>[
  HostColor('blue', 'Blue', Color(0xFF4D8DFF)),
  HostColor('cyan', 'Cyan', Color(0xFF4FE3F0)),
  HostColor('indigo', 'Indigo', Color(0xFF7B6CFF)),
  HostColor('lilac', 'Lilac', Color(0xFFC39BFF)),
  HostColor('magenta', 'Magenta', Color(0xFFFF4DDB)),
  HostColor('rose', 'Rose', Color(0xFFFF8FC7)),
  HostColor('white', 'White', Color(0xFFF2F2F2)),
  HostColor('grey', 'Grey', Color(0xFF8C8C8C)),
];

/// What is stored when the user chooses "None".
const noHostColor = 'none';

/// What a host without a stored choice gets: the last colour, grey. New hosts
/// start with it, and so do hosts saved before colours existed.
const defaultHostColorId = 'grey';

/// The colour to show for the stored [id]: the default grey when nothing (or
/// something this version does not know, for example from a newer app) is
/// stored, and null when the user chose [noHostColor].
HostColor? hostColorOf(String? id) {
  if (id == noHostColor) return null;
  for (final c in hostColors) {
    if (c.id == id) return c;
  }
  return hostColorOf(defaultHostColorId);
}

/// Width of the solid bar on the left edge of a host row.
const hostBarWidth = 8.0;

/// The tint behind a host row: the colour at low strength on the left, fading
/// to nothing a little past the middle, so the text on it stays readable.
LinearGradient hostRowGradient(Color color) => LinearGradient(
  colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
  stops: const [0, 0.65],
);
