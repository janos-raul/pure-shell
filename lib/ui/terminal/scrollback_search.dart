// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:xterm/xterm.dart';

/// One place where the search text occurs. [startY] and [endY] are buffer line
/// numbers (0 is the oldest scrollback line); [endX] is exclusive. A match
/// that crosses a wrapped line has [endY] > [startY].
@immutable
class SearchMatch {
  const SearchMatch(this.startX, this.startY, this.endX, this.endY);

  final int startX;
  final int startY;
  final int endX;
  final int endY;

  @override
  bool operator ==(Object other) =>
      other is SearchMatch &&
      other.startX == startX &&
      other.startY == startY &&
      other.endX == endX &&
      other.endY == endY;

  @override
  int get hashCode => Object.hash(startX, startY, endX, endY);

  @override
  String toString() => 'SearchMatch($startX,$startY - $endX,$endY)';
}

/// The most matches [findInBuffer] returns; more are not useful to step
/// through, and a search over a huge log must not stall the screen.
const maxSearchMatches = 5000;

/// Every place [query] occurs in [buffer], oldest first. Case is ignored.
///
/// Text that the terminal wrapped onto several lines is searched as one line,
/// so a word split by the wrap is found. A wide character (emoji, CJK) is one
/// character, and blank cells inside a line are spaces. The search reads the
/// terminal buffer on the device and nothing else.
List<SearchMatch> findInBuffer(
  Buffer buffer,
  String query, {
  int limit = maxSearchMatches,
}) {
  if (query.isEmpty) return const [];
  final needle = query.toLowerCase();
  final lines = buffer.lines;
  final matches = <SearchMatch>[];
  var y = 0;
  while (y < lines.length && matches.length < limit) {
    var end = y + 1;
    while (end < lines.length && lines[end].isWrapped) {
      end++;
    }
    _searchLogicalLine(buffer, y, end, needle, matches, limit);
    y = end;
  }
  return matches;
}

/// Searches buffer lines [from] to [to] (exclusive), one wrapped line.
void _searchLogicalLine(
  Buffer buffer,
  int from,
  int to,
  String needle,
  List<SearchMatch> out,
  int limit,
) {
  final text = StringBuffer();
  // For each UTF-16 unit of [text]: where it is, and how many cells it takes.
  final xs = <int>[];
  final ys = <int>[];
  final widths = <int>[];

  for (var y = from; y < to; y++) {
    final line = buffer.lines[y];
    // Every line but the last of a wrapped group is full to the margin.
    final length = y == to - 1 ? line.getTrimmedLength() : buffer.viewWidth;
    var skip = false; // the right half of a wide character
    for (var x = 0; x < length; x++) {
      if (skip) {
        skip = false;
        continue;
      }
      final cp = line.getCodePoint(x);
      final wide = cp != 0 && line.getWidth(x) == 2;
      skip = wide;
      final unit = cp == 0 ? ' ' : String.fromCharCode(cp);
      for (var i = 0; i < unit.length; i++) {
        xs.add(x);
        ys.add(y);
        widths.add(wide ? 2 : 1);
      }
      text.write(unit);
    }
  }
  if (text.isEmpty) return;

  final raw = text.toString();
  var haystack = raw.toLowerCase();
  // Lower-casing can change the length (a few scripts); then match case
  // sensitively rather than point at the wrong cells.
  if (haystack.length != raw.length) haystack = raw;

  var i = haystack.indexOf(needle);
  while (i >= 0 && out.length < limit) {
    final last = i + needle.length - 1;
    out.add(SearchMatch(xs[i], ys[i], xs[last] + widths[last], ys[last]));
    i = haystack.indexOf(needle, i + needle.length);
  }
}

/// The search over one terminal: the query, the matches, the one selected,
/// and the highlights drawn on the terminal.
///
/// The selected match starts at the newest one (that is usually what you are
/// looking for in a terminal). [previous] goes to an older match, [next] to a
/// newer one, both wrapping round.
class ScrollbackSearch extends ChangeNotifier {
  ScrollbackSearch({
    required this.terminal,
    required this.controller,
    required this.reveal,
  });

  final Terminal terminal;
  final TerminalController controller;

  /// Scrolls the view so the match is on screen.
  final void Function(SearchMatch match) reveal;

  /// Matches the highlight of the selected one and this many on each side are
  /// drawn; more would slow the painting for no use.
  static const highlightWindow = 150;

  static const matchColor = Color(0x555FA8FF);
  static const currentColor = Color(0xBB5FA8FF);

  String _query = '';
  List<SearchMatch> _matches = const [];
  int _current = -1;
  final _highlights = <TerminalHighlight>[];

  String get query => _query;
  List<SearchMatch> get matches => _matches;

  /// Index into [matches] of the selected one, or -1.
  int get current => _current;
  bool get hasMatches => _matches.isNotEmpty;

  /// More matches exist than [maxSearchMatches].
  bool get capped => _matches.length >= maxSearchMatches;

  /// Searches again with [query] and selects the newest match.
  void setQuery(String query) {
    _query = query;
    refresh(selectNewest: true);
  }

  /// Searches the buffer again (it may have grown). Keeps the selected match
  /// when it is still there, unless [selectNewest]. With [scroll] false the
  /// view is left where it is (new output arriving while the search is open).
  void refresh({bool selectNewest = false, bool scroll = true}) {
    final before = (_current >= 0 && _current < _matches.length)
        ? _matches[_current]
        : null;
    _matches = findInBuffer(terminal.buffer, _query);
    if (_matches.isEmpty) {
      _current = -1;
    } else if (selectNewest || before == null) {
      _current = _matches.length - 1;
    } else {
      final kept = _matches.indexOf(before);
      _current = kept >= 0 ? kept : _matches.length - 1;
    }
    _paint();
    if (scroll && _current >= 0) reveal(_matches[_current]);
    notifyListeners();
  }

  void next() => _step(1);

  void previous() => _step(-1);

  void _step(int by) {
    if (_matches.isEmpty) return;
    _current = (_current + by) % _matches.length;
    _paint();
    reveal(_matches[_current]);
    notifyListeners();
  }

  void _clearHighlights() {
    for (final h in _highlights) {
      h.dispose();
    }
    _highlights.clear();
  }

  void _paint() {
    _clearHighlights();
    if (_matches.isEmpty) return;
    final from = (_current - highlightWindow).clamp(0, _matches.length - 1);
    final to = (_current + highlightWindow).clamp(0, _matches.length - 1);
    final buffer = terminal.buffer;
    for (var i = from; i <= to; i++) {
      final m = _matches[i];
      if (m.endY >= buffer.lines.length) continue;
      _highlights.add(
        controller.highlight(
          p1: buffer.createAnchor(m.startX, m.startY),
          p2: buffer.createAnchor(m.endX, m.endY),
          color: i == _current ? currentColor : matchColor,
        ),
      );
    }
  }

  /// Removes the highlights; call when the search is closed.
  void close() {
    _clearHighlights();
    _query = '';
    _matches = const [];
    _current = -1;
    notifyListeners();
  }

  @override
  void dispose() {
    _clearHighlights();
    super.dispose();
  }
}
