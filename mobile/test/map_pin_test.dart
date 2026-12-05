import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spots/demo_repository.dart';
import 'package:spots/spot.dart';
import 'package:spots/spots_app.dart';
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

  Offset mercatorProject(LatLng p, double zoom) {
    final scale = 256.0 * math.pow(2.0, zoom);
    final x = (p.longitude + 180.0) / 360.0 * scale;
    final sinLat = math.sin(p.latitude * math.pi / 180.0).clamp(-0.9999, 0.9999);
    final y =
        (0.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * scale;
    return Offset(x, y);
  }

  LatLng mercatorUnproject(Offset px, double zoom) {
    final scale = 256.0 * math.pow(2.0, zoom);
    final lng = (px.dx / scale) * 360.0 - 180.0;
    final n = math.pi - 2.0 * math.pi * (px.dy / scale);
    final lat =
        (180.0 / math.pi) * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
    return LatLng(lat, lng);
  }

  test('ribuan tempat padat dikelompokkan tanpa saling menimpa di semua zoom', () {
    final rng = math.Random(42);
    final spots = <Spot>[
      for (var i = 0; i < 1200; i++)
        _spot(
          id: 's-$i',
          title: 'Tempat $i',
          lat: -7.2575 + (rng.nextDouble() - 0.5) * 0.25,
          lng: 112.7521 + (rng.nextDouble() - 0.5) * 0.25,
          placeId: 'p-$i',
        ),
      // Tempat berbeda namun berjarak hanya beberapa meter
      for (var i = 1200; i < 1210; i++)
        _spot(
          id: 's-$i',
          title: 'Warung Dekat $i',
          lat: -7.2600 + (i - 1200) * 0.00012,
          lng: 112.7400,
          placeId: 'p-$i',
        ),
    ];

    for (final zoom in [6.0, 11.0, 14.0, 17.0]) {
      final isBundleZoom = zoom < kMapBundleMaxZoom;
      final minW = isBundleZoom ? 78.0 : 62.0;
      final minH = isBundleZoom ? 78.0 : 64.0;
      final layout = computeMapPinLayout(
        spots: spots,
        zoom: zoom,
        project: (p) => mercatorProject(p, zoom),
        unproject: (px) => mercatorUnproject(px, zoom),
        minWidthPx: 62.0,
        minHeightPx: 64.0,
      );

      final groupedPlaces = layout.items.fold<int>(
        0,
        (sum, item) => sum + item.placeCount,
      );
      expect(groupedPlaces, spots.length);
      expect(layout.items.length, lessThan(spots.length));
      if (!isBundleZoom) {
        expect(layout.items.every((item) => !item.isBundle), isTrue);
      }

      for (var a = 0; a < layout.items.length; a++) {
        final pa = mercatorProject(layout.items[a].anchor, zoom);
        for (var b = a + 1; b < layout.items.length; b++) {
          final pb = mercatorProject(layout.items[b].anchor, zoom);
          final overlaps =
              (pa.dx - pb.dx).abs() < minW && (pa.dy - pb.dy).abs() < minH;
          expect(overlaps, isFalse, reason: 'Overlap di zoom $zoom: $a vs $b');
        }
      }
    }
  });

  test('bundle kecamatan aktif saat zoom out dan hilang saat zoom in', () {
    final spots = [
      // Kecamatan A (Surabaya pusat/Genteng) - 2 tempat
      _spot(
        id: 'a1',
        title: 'Rawon A',
        lat: -7.2614,
        lng: 112.7386,
        placeId: 'pa1',
      ),
      _spot(
        id: 'a2',
        title: 'Sate A',
        lat: -7.2585,
        lng: 112.7471,
        placeId: 'pa2',
      ),
      // Kecamatan B (~6 km di timur / Sukolilo) - 2 tempat
      _spot(
        id: 'b1',
        title: 'Kopi B',
        lat: -7.2890,
        lng: 112.7950,
        placeId: 'pb1',
      ),
      _spot(
        id: 'b2',
        title: 'Kantin B',
        lat: -7.2820,
        lng: 112.7960,
        placeId: 'pb2',
      ),
    ];

    // Zoom out (< 13.0): terbentuk 2 bundle kecamatan (masing-masing 2 tempat).
    final zoomedOut = computeMapPinLayout(
      spots: spots,
      zoom: 11.5,
      project: (p) => mercatorProject(p, 11.5),
      unproject: (px) => mercatorUnproject(px, 11.5),
    );
    expect(zoomedOut.items.length, 2);
    expect(zoomedOut.items.every((e) => e.isBundle && e.placeCount == 2), isTrue);

    // Zoom in (>= 13.0): tidak lagi bundle, menampilkan 4 lokasi masing-masing.
    final zoomedIn = computeMapPinLayout(
      spots: spots,
      zoom: 14.5,
      project: (p) => mercatorProject(p, 14.5),
      unproject: (px) => mercatorUnproject(px, 14.5),
    );
    expect(zoomedIn.items.length, 4);
    expect(zoomedIn.items.every((e) => !e.isBundle && !e.isCluster), isTrue);
  });

  test('tempat berdempetan diurai (spiderfy) tanpa saling menimpa', () {
    const zoom = 17.5;
    for (final count in [6, 10]) {
      final places = [
        for (var i = 0; i < count; i++)
          _spot(
            id: 'sp-$i',
            title: 'Kafe $i',
            lat: -6.9140,
            lng: 107.6090,
            placeId: 'place-$i',
          ),
      ];

      final collapsed = computeMapPinLayout(
        spots: places,
        project: (p) => mercatorProject(p, zoom),
        unproject: (px) => mercatorUnproject(px, zoom),
      );
      expect(collapsed.items.length, 1);
      expect(collapsed.items.first.placeCount, count);
      expect(collapsed.spiderLines, isEmpty);

      final expanded = computeMapPinLayout(
        spots: places,
        project: (p) => mercatorProject(p, zoom),
        unproject: (px) => mercatorUnproject(px, zoom),
        expandedSpotId: places.first.id,
      );
      expect(expanded.items.length, count);
      expect(expanded.spiderLines.length, count);
      expect(
        expanded.items.every((e) => !e.isCluster && e.isSpiderfied),
        isTrue,
      );

      for (var a = 0; a < expanded.items.length; a++) {
        final pa = mercatorProject(expanded.items[a].anchor, zoom);
        for (var b = a + 1; b < expanded.items.length; b++) {
          final pb = mercatorProject(expanded.items[b].anchor, zoom);
          final overlaps =
              (pa.dx - pb.dx).abs() < 62 && (pa.dy - pb.dy).abs() < 64;
          expect(overlaps, isFalse, reason: 'Spider overlap ($count): $a vs $b');
        }
      }
    }
  });

  test('viewport culling hanya merender pin di area layar', () {
    const zoom = 14.0;
    const center = LatLng(-7.2575, 112.7521);
    final centerPx = mercatorProject(center, zoom);
    final origin = centerPx - const Offset(195, 422);

    final spots = [
      _spot(id: 's0', title: 'Sby', lat: -7.2575, lng: 112.7521, placeId: 'p0'),
      _spot(id: 's1', title: 'Jkt', lat: -6.2088, lng: 106.8456, placeId: 'p1'),
    ];

    final layout = computeMapPinLayout(
      spots: spots,
      project: (p) => mercatorProject(p, zoom),
      unproject: (px) => mercatorUnproject(px, zoom),
      viewportSize: const Size(390, 844),
      viewportOrigin: origin,
    );

    expect(layout.items.length, 1);
    expect(layout.items.first.representative.id, 's0');
  });

  testWidgets('tap cluster padat mengurai pin atau membuka daftar spot', (
    tester,
  ) async {
    String? expandedId;
    String? pickedId;
    final spots = [
      for (var i = 0; i < 5; i++)
        _spot(
          id: 'c-$i',
          title: 'Spot $i',
          lat: -6.914,
          lng: 107.609,
          placeId: 'pl-$i',
        ),
    ];
    final map = MapController();

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FlutterMap(
              mapController: map,
              options: const MapOptions(
                initialCenter: LatLng(-6.914, 107.609),
                initialZoom: 16,
              ),
              children: [
                SpotsClusterPinsLayer(
                  spots: spots,
                  mapController: map,
                  expandedSpotId: expandedId,
                  onExpandedChanged: (id) => setState(() => expandedId = id),
                  onSelectGroup: (_, s) => setState(() => pickedId = s.id),
                  singleBuilder: (_, _, s, _) => GestureDetector(
                    onTap: () => setState(() => pickedId = s.id),
                    child: Container(color: blue, child: Text(s.title)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
    // Saat berdekatan di mode lokasi, tetap menampilkan 1 ikon lokasi utama + badge '5'.
    expect(find.text('Spot 0'), findsOneWidget);
    expect(find.text('Spot 4'), findsNothing);

    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();

    expect(find.text('Spot 0'), findsOneWidget);
    expect(find.text('Spot 4'), findsOneWidget);

    await tester.tap(find.text('Spot 2'));
    await tester.pumpAndSettle();
    expect(pickedId, 'c-2');

    map.dispose();
  });

  testWidgets('bundle kecamatan beranimasi di zoom out dan terbuka saat diketuk', (
    tester,
  ) async {
    final spots = [
      _spot(
        id: 'b-1',
        title: 'Warung 1',
        lat: -7.2600,
        lng: 112.7400,
        placeId: 'bp-1',
      ),
      _spot(
        id: 'b-2',
        title: 'Warung 2',
        lat: -7.2660,
        lng: 112.7460,
        placeId: 'bp-2',
      ),
    ];
    final map = MapController();

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: const MapOptions(
              initialCenter: LatLng(-7.2630, 112.7430),
              initialZoom: 11.5,
            ),
            children: [
              SpotsClusterPinsLayer(
                spots: spots,
                mapController: map,
                onSelectGroup: (_, _) {},
                singleBuilder: (_, _, s, _) => Text(s.title),
              ),
            ],
          ),
        ),
      ),
    );
    // Verifikasi widget animasi bundle berjalan mulus tanpa error.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('2'), findsOneWidget);
    expect(find.text('area'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(map.camera.zoom, greaterThanOrEqualTo(kMapBundleMaxZoom));
    expect(find.text('area'), findsNothing);
    expect(find.text('Warung 1'), findsOneWidget);
    expect(find.text('Warung 2'), findsOneWidget);

    map.dispose();
  });

  testWidgets('peta utama tidak memaksa memilih lokasi di awal', (tester) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final repo = DemoSpotsRepository();
    await tester.runAsync(() => repo.signIn('mira@mail.com', 'rahasia1'));

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SpotsShell(repo: repo),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    var petaFinder = find.text('Peta');
    if (petaFinder.evaluate().isEmpty) petaFinder = find.byTooltip('Peta');
    if (petaFinder.evaluate().isEmpty) {
      petaFinder = find.bySemanticsLabel('Peta');
    }
    await tester.tap(petaFinder.hitTestable().first);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    // Sebelum user mengetuk pin apa pun, tidak ada kartu spot yang dipaksa terbuka.
    expect(find.bySemanticsLabel('Lokasiku'), findsOneWidget);
    expect(find.bySemanticsLabel('Tutup pilihan spot'), findsNothing);
    expect(find.text('Rute'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('cluster sangat padat (>10 tempat) membuka sheet daftar spot', (
    tester,
  ) async {
    String? pickedId;
    final spots = [
      for (var i = 0; i < 15; i++)
        _spot(
          id: 'd-$i',
          title: 'Warung $i',
          lat: -6.914,
          lng: 107.609,
          placeId: 'p-$i',
        ),
    ];
    final map = MapController();

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: const MapOptions(
              initialCenter: LatLng(-6.914, 107.609),
              initialZoom: 17,
            ),
            children: [
              SpotsClusterPinsLayer(
                spots: spots,
                mapController: map,
                onExpandedChanged: (_) {},
                onSelectGroup: (_, s) => pickedId = s.id,
                singleBuilder: (_, _, s, _) => Text(s.title),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('15'), findsOneWidget);
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();

    expect(find.text('15 spot di area ini'), findsOneWidget);
    await tester.tap(find.text('Warung 1'));
    await tester.pumpAndSettle();
    expect(pickedId, 'd-1');

    map.dispose();
  });
}
