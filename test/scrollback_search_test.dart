import 'package:flutter_test/flutter_test.dart';
import 'package:pureshell/ui/terminal/scrollback_search.dart';
import 'package:xterm/xterm.dart';

Terminal term(String text, {int cols = 40, int rows = 5, int maxLines = 200}) {
  final t = Terminal(maxLines: maxLines);
  t.resize(cols, rows);
  t.write(text);
  return t;
}

void main() {
  group('findInBuffer', () {
    test('finds every match, oldest first, ignoring case', () {
      final t = term('Hello world\r\nsay HELLO again\r\nhello');
      final m = findInBuffer(t.buffer, 'hello');
      expect(m, const [
        SearchMatch(0, 0, 5, 0),
        SearchMatch(4, 1, 9, 1),
        SearchMatch(0, 2, 5, 2),
      ]);
    });

    test('no match and an empty query find nothing', () {
      final t = term('abc');
      expect(findInBuffer(t.buffer, 'xyz'), isEmpty);
      expect(findInBuffer(t.buffer, ''), isEmpty);
    });

    test('searches the scrollback, not only the screen', () {
      final t = term(
        [for (var i = 0; i < 30; i++) 'line $i'].join('\r\n'),
        rows: 5,
      );
      expect(t.buffer.lines.length, greaterThan(5));
      final m = findInBuffer(t.buffer, 'line 3');
      expect(m.map((e) => e.startY), [3]);
    });

    test('blank cells inside a line are spaces', () {
      final t = term('ls\x1b[10Gdir');
      expect(findInBuffer(t.buffer, 'ls  '), hasLength(1));
      expect(findInBuffer(t.buffer, 'ls dir'), isEmpty);
    });

    test('a word split by the terminal wrap is found', () {
      final t = term('0123456789abcdefghij', cols: 10);
      expect(t.buffer.lines[1].isWrapped, isTrue);
      final m = findInBuffer(t.buffer, '89ab');
      expect(m, const [SearchMatch(8, 0, 2, 1)]);
    });

    test('a wide character is one character and two cells', () {
      final t = term('好S256 好');
      final m = findInBuffer(t.buffer, 'S256');
      expect(m, const [SearchMatch(2, 0, 6, 0)], reason: 'after 2 cells');
      expect(findInBuffer(t.buffer, '好 '), isEmpty);
      expect(findInBuffer(t.buffer, '好'), hasLength(2));
    });

    test('an emoji from Unicode 13 takes two cells (xterm fork fix)', () {
      final t = term('\u{1FA99}S256');
      expect(findInBuffer(t.buffer, 'S256'), const [SearchMatch(2, 0, 6, 0)]);
    });

    test('stops at the limit', () {
      final t = term('aaaa');
      expect(findInBuffer(t.buffer, 'a', limit: 3), hasLength(3));
    });

    test('matches do not overlap', () {
      final t = term('aaaa');
      expect(findInBuffer(t.buffer, 'aa'), hasLength(2));
    });
  });

  group('ScrollbackSearch', () {
    late Terminal t;
    late TerminalController controller;
    late List<SearchMatch> revealed;
    late ScrollbackSearch s;

    setUp(() {
      t = term('one foo\r\ntwo foo\r\nthree foo');
      controller = TerminalController();
      revealed = [];
      s = ScrollbackSearch(
        terminal: t,
        controller: controller,
        reveal: revealed.add,
      );
    });

    tearDown(() {
      s.dispose();
      controller.dispose();
    });

    test('starts at the newest match and reveals it', () {
      s.setQuery('foo');
      expect(s.matches, hasLength(3));
      expect(s.current, 2);
      expect(revealed.last, s.matches[2]);
    });

    test('previous goes to older matches, next to newer, both wrap', () {
      s.setQuery('foo');
      s.previous();
      expect(s.current, 1);
      s.previous();
      s.previous();
      expect(s.current, 2, reason: 'wrapped from the oldest to the newest');
      s.next();
      expect(s.current, 0, reason: 'wrapped from the newest to the oldest');
      expect(revealed.last, s.matches[0]);
    });

    test('highlights each match, the selected one stronger', () {
      s.setQuery('foo');
      expect(controller.highlights, hasLength(3));
      final colors = controller.highlights.map((h) => h.color).toList();
      expect(
        colors.where((c) => c == ScrollbackSearch.currentColor),
        hasLength(1),
      );
      expect(controller.highlights.last.color, ScrollbackSearch.currentColor);
    });

    test('no match: nothing selected, no highlights, no reveal', () {
      s.setQuery('nope');
      expect(s.hasMatches, isFalse);
      expect(s.current, -1);
      expect(controller.highlights, isEmpty);
      expect(revealed, isEmpty);
      s.next();
      s.previous();
      expect(s.current, -1);
    });

    test('a new query replaces the highlights', () {
      s.setQuery('foo');
      s.setQuery('two');
      expect(controller.highlights, hasLength(1));
    });

    test('refresh keeps the selected match when the buffer grows', () {
      s.setQuery('foo');
      s.previous(); // the middle one
      final selected = s.matches[s.current];
      t.write('\r\nfour foo');
      s.refresh();
      expect(s.matches, hasLength(4));
      expect(s.matches[s.current], selected);
    });

    test('close removes the highlights and forgets the query', () {
      s.setQuery('foo');
      s.close();
      expect(controller.highlights, isEmpty);
      expect(s.query, '');
      expect(s.matches, isEmpty);
    });
  });
}
