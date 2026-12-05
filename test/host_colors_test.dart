import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pureshell/core/hosts/host.dart';
import 'package:pureshell/ui/host_colors.dart';
import 'package:pureshell/ui/theme.dart';

double _hue(Color c) => HSLColor.fromColor(c).hue;

double _hueDistance(Color a, Color b) {
  final d = (_hue(a) - _hue(b)).abs();
  return min(d, 360 - d);
}

void main() {
  group('palette', () {
    test('has 8 colours with unique ids, names and values', () {
      expect(hostColors, hasLength(8));
      expect({for (final c in hostColors) c.id}, hasLength(8));
      expect({for (final c in hostColors) c.name}, hasLength(8));
      expect({for (final c in hostColors) c.color}, hasLength(8));
    });

    test('stays clear of red, amber and the green accent', () {
      final green = pureShellTheme().colorScheme.primary;
      for (final c in hostColors) {
        final hsl = HSLColor.fromColor(c.color);
        // Whites and greys have no hue to confuse.
        if (hsl.saturation < 0.2) continue;
        for (final reserved in [errorRed, warningAmber, green]) {
          expect(
            _hueDistance(c.color, reserved),
            greaterThanOrEqualTo(25),
            reason: '${c.id} is too close to a reserved colour',
          );
        }
      }
    });

    test('every colour is readable on black', () {
      for (final c in hostColors) {
        expect(
          c.color.computeLuminance(),
          greaterThan(0.2),
          reason: '${c.id} is too dark on black',
        );
      }
    });

    test('grey is the last colour and the default', () {
      expect(hostColors.last.id, defaultHostColorId);
      expect(defaultHostColorId, 'grey');
    });

    test('hostColorOf: known, default, none and unknown ids', () {
      expect(hostColorOf('blue'), hostColors.first);
      expect(hostColorOf(null), hostColors.last, reason: 'nothing stored');
      expect(hostColorOf('from-a-newer-app'), hostColors.last);
      expect(hostColorOf(noHostColor), isNull, reason: 'chosen: None');
    });
  });

  group('Host.colorTag', () {
    const host = Host(
      id: 'a',
      label: 'l',
      hostname: 'h.example',
      username: 'u',
      colorTag: 'magenta',
    );

    test('JSON round trip', () {
      final json =
          jsonDecode(jsonEncode(host.toJson())) as Map<String, dynamic>;
      expect(json['colorTag'], 'magenta');
      expect(Host.fromJson(json), host);
    });

    test('a host without a colour does not write the field', () {
      final json = host.copyWith(clearColor: true).toJson();
      expect(json.containsKey('colorTag'), isFalse);
    });

    test('a record saved before colours existed has none', () {
      final old = Host.fromJson({
        'id': '1',
        'label': 'l',
        'hostname': 'h',
        'username': 'u',
      });
      expect(old.colorTag, isNull);
    });

    test('copyWith keeps, changes and clears it', () {
      expect(host.copyWith(label: 'x').colorTag, 'magenta');
      expect(host.copyWith(colorTag: 'blue').colorTag, 'blue');
      expect(host.copyWith(clearColor: true).colorTag, isNull);
    });
  });
}
