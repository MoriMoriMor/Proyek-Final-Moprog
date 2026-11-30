import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spots/spot.dart';
import 'package:spots/ui/earth_globe.dart';
import 'package:spots/ui/map_pin.dart';
import 'package:spots/ui/theme.dart';

Spot _spot({
  required String id,
  required String title,
  required double lat,
  required double lng,
  String? placeId,
  int likes = 1,
}) => Spot(
  id: id,
  ownerId: 'u1',
  author: 'Warga',
  title: title,
  city: 'Surabaya',
  category: 'kuliner',
  story: '',
  lat: lat,
  lng: lng,
  media: const [],
  likes: likes,
  saves: 0,
  comments: 0,
  liked: false,
  saved: false,
  placeId: placeId,
);

void main() {
  test('beberapa post pada satu tempat digabung jadi satu grup dan satu label', () {
    final spots = [
      _spot(
        id: 's1',
        title: 'tempat',
        lat: -7.2820,
        lng: 112.7950,
        placeId: 'p-its',
        likes: 2,
      ),
      _spot(
        id: 's2',
        title: 'tempat',
        lat: -7.2821,
        lng: 112.7951,
        placeId: 'p-its',
        likes: 9,
      ),
      // Post tanpa placeId tetapi nama & lokasi di tempat yang sama (< 250 m)
      _spot(
        id: 's3',
        title: '  TEMPAT ',
        lat: -7.2822,
        lng: 112.7952,
        likes: 4,
      ),
      // Tempat berbeda
      _spot(
        id: 's4',
        title: 'rawon setan',
        lat: -7.2590,
        lng: 112.7380,
        placeId: 'p-rawon',
      ),
    ];

    final groups = groupSpotsByPlace(spots);
    expect(groups.length, 2);
    expect(groups.first.indices, [0, 1, 2]);
    // Saat tidak fokus, wakil grup adalah yang paling ramai (s2)
    expect(groups.first.representative(spots).id, 's2');
    // Saat fokus ke indeks 0, wakil mengikuti spot fokus
    expect(groups.first.representative(spots, 0).id, 's1');

    // Bahkan bila dua permintaan label identik berdekatan masuk ke solver kartografi,
    // hanya 1 label berkapitalisasi rapi ("Tempat") yang digambar dan menghindar dari _MeDot.
    const pinTip = Offset(180, 160);
    final pRect = chibiPinBounds(tipAnchor: pinTip, size: 44);
    final meDotRect = Rect.fromCircle(center: const Offset(180, 170), radius: 13);

    final labels = solveCartographicMapLabels(
      safeBounds: const Rect.fromLTWH(8, 8, 360, 420),
      requests: [
        PinLabelRequest(
          tipAnchor: pinTip,
          pinRect: pRect,
          color: tomato,
          label: 'tempat',
          active: true,
        ),
        PinLabelRequest(
          tipAnchor: const Offset(184, 162),
          pinRect: pRect,
          color: tomato,
          label: 'tempat',
        ),
      ],
      obstacles: [pRect, meDotRect],
    );

    expect(labels.length, 1);
    expect(labels.single.label, 'Tempat');
    expect(labels.single.rect.overlaps(pRect), isFalse);
    expect(labels.single.rect.overlaps(meDotRect), isFalse);
    // Karena bagian bawah terhalang _MeDot, solver memindahkan ke kanan kepala pin (rata kiri)
    expect(labels.single.side, PinLabelSide.right);
    expect(labels.single.textPainter.textAlign, TextAlign.left);
  });

  test('formatPlaceLabel merapikan huruf kecil tanpa merusak singkatan', () {
    expect(formatPlaceLabel('tempat'), 'Tempat');
    expect(formatPlaceLabel('warkop pojok keputih'), 'Warkop Pojok Keputih');
    expect(formatPlaceLabel('Kantin ITS'), 'Kantin ITS');
  });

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
