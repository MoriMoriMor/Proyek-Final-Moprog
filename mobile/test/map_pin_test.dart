import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spots/ui/earth_globe.dart';
import 'package:spots/ui/map_pin.dart';
import 'package:spots/ui/theme.dart';

void main() {
  test('label pin yang berdekatan vertikal (Istanbul & Kairo) tidak menimpa pin', () {
    const istanbulTip = Offset(180, 140);
    const kairoTip = Offset(186, 182);
    final istanbulRect = chibiPinBounds(tipAnchor: istanbulTip, size: 30);
    final kairoRect = chibiPinBounds(tipAnchor: kairoTip, size: 30);
    final obstacles = [istanbulRect, kairoRect];

    final placed = solvePinLabels(
      safeBounds: const Rect.fromLTWH(4, 4, 352, 372),
      requests: [
        PinLabelRequest(
          tipAnchor: kairoTip,
          pinRect: kairoRect,
          color: grape,
          label: 'Kairo',
        ),
        PinLabelRequest(
          tipAnchor: istanbulTip,
          pinRect: istanbulRect,
          color: yellow,
          label: 'Istanbul',
        ),
      ],
      pinObstacles: obstacles,
    );

    expect(placed.length, 2);
    for (final label in placed) {
      for (final pin in obstacles) {
        expect(
          label.rect.overlaps(pin),
          isFalse,
          reason: 'Label ${label.label} tidak boleh menimpa pin mana pun',
        );
      }
    }
    expect(placed[0].rect.overlaps(placed[1].rect), isFalse);
  });

  test('putaran penuh globe 360 derajat bebas tumpang tindih label dan pin', () {
    const centerLatRad = -4.5 * math.pi / 180.0;
    const tiltRad = 9.5 * math.pi / 180.0;
    final cp = math.cos(centerLatRad), sp = math.sin(centerLatRad);
    final ct = math.cos(tiltRad), st = math.sin(tiltRad);

    final units = [
      for (final s in kGlobeSpots)
        () {
          final phi = s.lat * math.pi / 180.0;
          final lam = s.lon * math.pi / 180.0;
          final cphi = math.cos(phi);
          return (cphi * math.sin(lam), math.sin(phi), cphi * math.cos(lam));
        }(),
    ];

    for (final (viewSize, radius) in const [
      (Size(360, 360), 138.0),
      (Size(640, 640), 210.0),
    ]) {
      final center = Offset(viewSize.width * .5, viewSize.height * .51);
      final safe = Rect.fromLTWH(4, 4, viewSize.width - 8, viewSize.height - 8);

      for (var deg = 0; deg < 360; deg += 2) {
        final lonRad = deg * math.pi / 180.0;
        final cl = math.cos(lonRad), sl = math.sin(lonRad);

        final visible = <(int idx, double x, double y, double z)>[];
        for (var i = 0; i < units.length; i++) {
          final (ux, uy, uz) = units[i];
          final x1 = ux * cl - uz * sl;
          final z1 = ux * sl + uz * cl;
          final y2 = uy * cp - z1 * sp;
          final z2 = uy * sp + z1 * cp;
          if (z2 <= 0.10) continue;
          visible.add((i, x1 * ct - y2 * st, x1 * st + y2 * ct, z2));
        }
        visible.sort((a, b) => a.$4.compareTo(b.$4));

        final obstacles = <Rect>[];
        final requests = <PinLabelRequest>[];
        for (final (idx, x, y, z) in visible) {
          final spot = kGlobeSpots[idx];
          final cat = categoryOf(spot.categoryKey);
          final depthScale = (.76 + .24 * z).clamp(.76, 1.0);
          final pinSize = (radius * .19).clamp(22.0, 33.0) * depthScale;
          final anchor = Offset(center.dx + x * radius, center.dy - y * radius);
          final pRect = chibiPinBounds(tipAnchor: anchor, size: pinSize);
          obstacles.add(pRect);
          if (z > 0.20) {
            requests.add(
              PinLabelRequest(
                tipAnchor: anchor,
                pinRect: pRect,
                color: cat.color,
                label: spot.city,
              ),
            );
          }
        }

        final placed = solvePinLabels(
          safeBounds: safe,
          requests: requests.reversed.toList(),
          pinObstacles: obstacles,
          fontSize: (radius * .066).clamp(9.5, 11.5),
        );

        for (var i = 0; i < placed.length; i++) {
          expect(safe.contains(placed[i].rect.topLeft), isTrue);
          expect(safe.contains(placed[i].rect.bottomRight), isTrue);
          for (final pin in obstacles) {
            expect(
              placed[i].rect.overlaps(pin),
              isFalse,
              reason: 'Sudut $deg°: label ${placed[i].label} menimpa pin',
            );
          }
          for (var j = i + 1; j < placed.length; j++) {
            expect(
              placed[i].rect.overlaps(placed[j].rect),
              isFalse,
              reason:
                  'Sudut $deg°: label ${placed[i].label} menimpa ${placed[j].label}',
            );
          }
        }
      }
    }
  });
}
