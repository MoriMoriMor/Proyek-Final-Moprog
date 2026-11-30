import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../spot.dart';
import 'theme.dart';

/// Warna latar kanvas peta sebelum ubin selesai dimuat agar menyatu dengan
/// palet langit pastel Spots.
const spotsMapCanvasColor = Color(0xFFEAF2FC);

/// Lapisan ubin peta artistik bergaya ilustrasi pastel Spots: laut biru langit,
/// taman hijau mint lembut, jalan krem-aprikot hangat, tanpa kerumunan atap
/// bangunan abu-abu atau garis batas ungu putus-putus.
class SpotsMapTileLayer extends StatelessWidget {
  const SpotsMapTileLayer({super.key});

  static const ColorFilter _spotsPastelMatrix = ColorFilter.matrix(<double>[
    1.2582, -0.9003, 0.6692, 0, 0.81,
    0.3803, 0.4341, 0.0864, 0, 35.45,
    -0.1974, 0.1378, 0.8824, 0, 54.31,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: _spotsPastelMatrix,
    child: TileLayer(
      urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
      subdomains: const ['a', 'b', 'c'],
      maxNativeZoom: 18,
      userAgentPackageName: 'com.spots.app',
    ),
  );
}

/// Posisi relatif label terhadap badan pin agar perataan teks mengikuti kaidah
/// kartografi (rata tengah di atas/bawah, rata kiri di kanan, rata kanan di kiri).
enum PinLabelSide { below, above, right, left }

/// Permintaan penempatan label nama lokasi untuk satu pin.
class PinLabelRequest {
  const PinLabelRequest({
    required this.tipAnchor,
    required this.pinRect,
    required this.color,
    required this.label,
    this.alpha = 1.0,
    this.active = false,
  });

  final Offset tipAnchor;
  final Rect pinRect;
  final Color color;
  final String label;
  final double alpha;
  final bool active;
}

/// Hasil penempatan label pin yang sudah dijamin bebas tabrakan dengan semua
/// pin maupun label lain.
class PlacedPinLabel {
  const PlacedPinLabel({
    required this.rect,
    required this.side,
    required this.color,
    required this.label,
    required this.alpha,
    required this.active,
    required this.textPainter,
    this.strokePainter,
    this.shadowPainter,
    required this.dotSize,
    required this.padH,
    required this.gap,
  });

  final Rect rect;
  final PinLabelSide side;
  final Color color;
  final String label;
  final double alpha;
  final bool active;
  final TextPainter textPainter;
  final TextPainter? strokePainter;
  final TextPainter? shadowPainter;
  final double dotSize, padH, gap;
}

/// Kelompok beberapa postingan `Spot` yang mengacu pada satu tempat yang sama
/// di peta supaya tidak muncul pin atau label ganda.
class MapPlaceGroup {
  MapPlaceGroup({required this.indices});

  final List<int> indices;

  bool isActive(int focusedIndex) => indices.contains(focusedIndex);

  Spot representative(List<Spot> spots, [int focusedIndex = -1]) {
    if (indices.contains(focusedIndex)) return spots[focusedIndex];
    var best = spots[indices.first];
    var bestScore = best.viralScore();
    for (final idx in indices.skip(1)) {
      final candidate = spots[idx];
      final score = candidate.viralScore();
      if (score > bestScore) {
        best = candidate;
        bestScore = score;
      }
    }
    return best;
  }
}

/// Normalisasi nama tempat untuk pencocokan duplikat.
String normalizePlaceKey(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Rapikan kapitalisasi nama tempat untuk label peta: bila pengguna mengetik
/// huruf kecil semua (mis. "tempat" atau "warkop pojok"), ubah ke Title Case
/// ("Tempat", "Warkop Pojok"), namun tetap pertahankan singkatan seperti "ITS".
String formatPlaceLabel(String raw) {
  final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.isEmpty) return '';
  if (clean != clean.toLowerCase()) return clean;
  return clean
      .split(' ')
      .map(
        (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
      )
      .join(' ');
}

double _approxMeters(double lat1, double lng1, double lat2, double lng2) {
  final midLatRad = ((lat1 + lat2) * .5) * math.pi / 180.0;
  final dx = (lng1 - lng2) * math.cos(midLatRad) * 111320.0;
  final dy = (lat1 - lat2) * 110540.0;
  return math.sqrt(dx * dx + dy * dy);
}

/// Gabungkan postingan yang mengacu pada satu tempat yang sama (`placeId` sama,
/// nama tempat sama dalam radius 250 m, atau titik koordinat identik <= 12 m)
/// menjadi satu entri peta agar hanya ada 1 pin dan 1 label per tempat.
List<MapPlaceGroup> groupSpotsByPlace(List<Spot> spots) {
  if (spots.isEmpty) return const [];
  final groups = <MapPlaceGroup>[];

  for (var i = 0; i < spots.length; i++) {
    final s = spots[i];
    if (!s.lat.isFinite || !s.lng.isFinite) continue;
    final sPlace = s.placeId?.trim() ?? '';
    final sName = normalizePlaceKey(s.title);

    MapPlaceGroup? matched;
    for (final g in groups) {
      final anchor = spots[g.indices.first];
      final aPlace = anchor.placeId?.trim() ?? '';
      if (sPlace.isNotEmpty && aPlace.isNotEmpty) {
        if (sPlace == aPlace) {
          matched = g;
          break;
        }
        continue;
      }
      final distM = _approxMeters(s.lat, s.lng, anchor.lat, anchor.lng);
      final aName = normalizePlaceKey(anchor.title);
      if ((sName.isNotEmpty && sName == aName && distM <= 250.0) ||
          distM <= 12.0) {
        matched = g;
        break;
      }
    }

    if (matched != null) {
      matched.indices.add(i);
    } else {
      groups.add(MapPlaceGroup(indices: [i]));
    }
  }
  return groups;
}

/// Hitung kotak pembatas layar dari sebuah pin chibi berdasar titik ujung bawah.
Rect chibiPinBounds({
  required Offset tipAnchor,
  required double size,
  double sx = 1.0,
  double sy = 1.0,
}) {
  final h = size * 1.16 * sy;
  final r = size * .46 * sx;
  return Rect.fromLTRB(
    tipAnchor.dx - r - 1.5,
    tipAnchor.dy - h - 1.5,
    tipAnchor.dx + r + 1.5,
    tipAnchor.dy + 1.5,
  );
}

/// Tempatkan label kapsul (untuk ilustrasi globe 3D) di sekitar pin dengan
/// jaminan tidak pernah menimpa badan pin mana pun ataupun label lain.
List<PlacedPinLabel> solvePinLabels({
  required Rect safeBounds,
  required List<PinLabelRequest> requests,
  required List<Rect> pinObstacles,
  double fontSize = 11.0,
  double maxTextWidth = 128.0,
  double pinClearance = 2.5,
  double labelClearance = 3.5,
}) {
  if (requests.isEmpty || safeBounds.isEmpty) return const [];

  const dotSize = 5.5;
  const padH = 8.5;
  const padV = 3.8;
  const gap = 5.0;

  final placed = <PlacedPinLabel>[];
  final placedRects = <Rect>[];
  final seenKeys = <(String key, Offset tip)>[];

  for (final req in requests) {
    final text = formatPlaceLabel(req.label);
    if (text.isEmpty || req.alpha <= 0.05) continue;
    final normKey = normalizePlaceKey(text);
    if (seenKeys.any(
      (e) => e.$1 == normKey && (e.$2 - req.tipAnchor).distance < 180.0,
    )) {
      continue;
    }

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontBody,
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
          letterSpacing: -.1,
          color: ink.withValues(alpha: req.alpha),
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxTextWidth);

    final pillW = padH + dotSize + gap + tp.width + padH;
    final pillH = math.max(tp.height, dotSize) + padV * 2;
    final pRect = req.pinRect;
    final cx = req.tipAnchor.dx;
    final headCy = pRect.top + pRect.height * .42;

    final candidates = <(PinLabelSide, Rect)>[
      (
        PinLabelSide.below,
        Rect.fromLTWH(cx - pillW * .5, pRect.bottom + 3.5, pillW, pillH),
      ),
      (
        PinLabelSide.above,
        Rect.fromLTWH(cx - pillW * .5, pRect.top - pillH - 4.0, pillW, pillH),
      ),
      (
        PinLabelSide.right,
        Rect.fromLTWH(pRect.right + 4.5, headCy - pillH * .5, pillW, pillH),
      ),
      (
        PinLabelSide.left,
        Rect.fromLTWH(
          pRect.left - 4.5 - pillW,
          headCy - pillH * .5,
          pillW,
          pillH,
        ),
      ),
      (
        PinLabelSide.below,
        Rect.fromLTWH(cx - pillW * .5 - 14.0, pRect.bottom + 3.5, pillW, pillH),
      ),
      (
        PinLabelSide.below,
        Rect.fromLTWH(cx - pillW * .5 + 14.0, pRect.bottom + 3.5, pillW, pillH),
      ),
      (
        PinLabelSide.above,
        Rect.fromLTWH(
          cx - pillW * .5 - 14.0,
          pRect.top - pillH - 4.0,
          pillW,
          pillH,
        ),
      ),
      (
        PinLabelSide.above,
        Rect.fromLTWH(
          cx - pillW * .5 + 14.0,
          pRect.top - pillH - 4.0,
          pillW,
          pillH,
        ),
      ),
    ];

    (PinLabelSide, Rect)? chosen;
    for (final cand in candidates) {
      final rect = cand.$2;
      if (rect.left < safeBounds.left ||
          rect.right > safeBounds.right ||
          rect.top < safeBounds.top ||
          rect.bottom > safeBounds.bottom) {
        continue;
      }
      final paddedForPins = rect.inflate(pinClearance);
      if (pinObstacles.any((pin) => pin.overlaps(paddedForPins))) {
        continue;
      }
      final paddedForLabels = rect.inflate(labelClearance);
      if (placedRects.any((other) => other.overlaps(paddedForLabels))) {
        continue;
      }
      chosen = cand;
      break;
    }

    if (chosen == null) continue;
    placedRects.add(chosen.$2);
    seenKeys.add((normKey, req.tipAnchor));
    placed.add(
      PlacedPinLabel(
        rect: chosen.$2,
        side: chosen.$1,
        color: req.color,
        label: text,
        alpha: req.alpha,
        active: req.active,
        textPainter: tp,
        dotSize: dotSize,
        padH: padH,
        gap: gap,
      ),
    );
  }

  return placed;
}

/// Tempatkan label peta bergaya kartografi standar desainer (Apple Maps /
/// Google Maps): tipografi bersih ber-halo putih tanpa kotak pil tebal ataupun
/// titik duplikat, maksimal 2 baris, perataan teks mengikuti sisi pin, dan
/// hanya 1 label untuk setiap tempat.
List<PlacedPinLabel> solveCartographicMapLabels({
  required Rect safeBounds,
  required List<PinLabelRequest> requests,
  required List<Rect> obstacles,
  double maxTextWidth = 114.0,
  double obstacleClearance = 2.5,
  double labelClearance = 4.0,
}) {
  if (requests.isEmpty || safeBounds.isEmpty) return const [];

  final placed = <PlacedPinLabel>[];
  final placedRects = <Rect>[];
  final seenKeys = <(String key, Offset tip)>[];

  TextPainter buildPainter(
    String text,
    TextAlign align,
    TextStyle style,
  ) => TextPainter(
    text: TextSpan(text: text, style: style),
    textAlign: align,
    textDirection: TextDirection.ltr,
    maxLines: 2,
    ellipsis: '…',
  )..layout(maxWidth: maxTextWidth);

  for (final req in requests) {
    final text = formatPlaceLabel(req.label);
    if (text.isEmpty || req.alpha <= 0.05) continue;

    final normKey = normalizePlaceKey(text);
    if (seenKeys.any(
      (e) => e.$1 == normKey && (e.$2 - req.tipAnchor).distance < 240.0,
    )) {
      continue;
    }

    final fSize = req.active ? 13.0 : 12.0;
    final weight = req.active ? FontWeight.w900 : FontWeight.w800;
    final fillColor = (req.active
            ? Color.lerp(req.color, ink, .64)!
            : Color.lerp(req.color, ink, .72)!)
        .withValues(alpha: req.alpha);

    final baseStyle = TextStyle(
      fontFamily: fontBody,
      fontWeight: weight,
      fontSize: fSize,
      letterSpacing: -.15,
      height: 1.14,
      color: fillColor,
    );

    final probe = buildPainter(text, TextAlign.center, baseStyle);
    const padX = 3.0;
    const padY = 2.0;
    final w = probe.width + padX * 2;
    final h = probe.height + padY * 2;
    final pRect = req.pinRect;
    final cx = req.tipAnchor.dx;
    final headCy = pRect.top + pRect.height * .42;

    // Standar kartografi peta: utamakan tepat di bawah ujung pin (rata tengah)
    // atau di kanan/kiri kepala pin (rata kiri/kanan), lalu di atas kepala pin.
    final candidates = <(PinLabelSide, Rect)>[
      (PinLabelSide.below, Rect.fromLTWH(cx - w * .5, pRect.bottom + 3.0, w, h)),
      (
        PinLabelSide.right,
        Rect.fromLTWH(pRect.right + 5.0, headCy - h * .5, w, h),
      ),
      (
        PinLabelSide.left,
        Rect.fromLTWH(pRect.left - 5.0 - w, headCy - h * .5, w, h),
      ),
      (
        PinLabelSide.above,
        Rect.fromLTWH(cx - w * .5, pRect.top - h - 3.5, w, h),
      ),
    ];

    (PinLabelSide, Rect)? chosen;
    for (final cand in candidates) {
      final rect = cand.$2;
      if (rect.left < safeBounds.left ||
          rect.right > safeBounds.right ||
          rect.top < safeBounds.top ||
          rect.bottom > safeBounds.bottom) {
        continue;
      }
      if (obstacles.any((obs) => obs.overlaps(rect.inflate(obstacleClearance)))) {
        continue;
      }
      if (placedRects.any((other) => other.overlaps(rect.inflate(labelClearance)))) {
        continue;
      }
      chosen = cand;
      break;
    }

    if (chosen == null) continue;
    final side = chosen.$1;
    final rect = chosen.$2;
    final align = switch (side) {
      PinLabelSide.right => TextAlign.left,
      PinLabelSide.left => TextAlign.right,
      PinLabelSide.below || PinLabelSide.above => TextAlign.center,
    };

    final fillPainter = align == TextAlign.center
        ? probe
        : buildPainter(text, align, baseStyle);

    final strokeWidth = req.active ? 3.8 : 3.3;
    final strokePainter = buildPainter(
      text,
      align,
      baseStyle.copyWith(
        color: null,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .98 * req.alpha),
      ),
    );
    final shadowPainter = buildPainter(
      text,
      align,
      baseStyle.copyWith(
        color: null,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + .8
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF0B1536).withValues(alpha: .16 * req.alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.3),
      ),
    );

    placedRects.add(rect);
    seenKeys.add((normKey, req.tipAnchor));
    placed.add(
      PlacedPinLabel(
        rect: rect,
        side: side,
        color: req.color,
        label: text,
        alpha: req.alpha,
        active: req.active,
        textPainter: fillPainter,
        strokePainter: strokePainter,
        shadowPainter: shadowPainter,
        dotSize: 0,
        padH: padX,
        gap: 0,
      ),
    );
  }

  return placed;
}

/// Gambar kapsul label putih bersih untuk ilustrasi globe 3D.
void paintPlacedPinLabels(Canvas canvas, List<PlacedPinLabel> labels) {
  for (final item in labels) {
    final rect = item.rect;
    final alpha = item.alpha;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(99));

    canvas.drawRRect(
      rrect.shift(const Offset(0, 1.8)),
      Paint()
        ..color = const Color(0xFF06102B).withValues(alpha: .22 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = line.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      Offset(rect.left + item.padH + item.dotSize * .5, rect.center.dy),
      item.dotSize * .5,
      Paint()..color = item.color.withValues(alpha: alpha),
    );
    item.textPainter.paint(
      canvas,
      Offset(
        rect.left + item.padH + item.dotSize + item.gap,
        rect.top + (rect.height - item.textPainter.height) * .5,
      ),
    );
  }
}

/// Gambar label kartografi ber-halo putih tajam untuk peta jalan OpenStreetMap.
void paintCartographicMapLabels(Canvas canvas, List<PlacedPinLabel> labels) {
  for (final item in labels) {
    final offset = Offset(
      item.rect.left + item.padH,
      item.rect.top + (item.rect.height - item.textPainter.height) * .5,
    );
    item.shadowPainter?.paint(canvas, offset + const Offset(0, .8));
    item.strokePainter?.paint(canvas, offset);
    item.textPainter.paint(canvas, offset);
  }
}

/// Gambar pin tetesan air 3D bergaya chibi Spots (dipakai bersama oleh globe
/// 3D dan seluruh peta OpenStreetMap asli).
void paintChibiPin({
  required Canvas canvas,
  required Offset anchor,
  required double size,
  required Color color,
  required String categoryKey,
  double sx = 1.0,
  double sy = 1.0,
  double alpha = 1.0,
  bool active = false,
  bool withMapShadow = false,
}) {
  final h = size * 1.16;
  final r = size * .46;
  final cy = -h + size * .48;

  canvas.save();
  canvas.translate(anchor.dx, anchor.dy);
  canvas.scale(sx, sy);

  // Cincin pendar lembut saat pin sedang dipilih di peta
  if (active) {
    canvas.drawCircle(
      Offset(0, cy),
      r * 1.24,
      Paint()..color = color.withValues(alpha: .24 * alpha),
    );
  }

  // Bayangan kontak di titik lokasi
  canvas.drawOval(
    Rect.fromCenter(
      center: const Offset(0, -1.0),
      width: size * (active ? .50 : .42),
      height: active ? 5.0 : 4.0,
    ),
    Paint()..color = const Color(0xFF06102E).withValues(alpha: .30 * alpha),
  );

  final pin = Path()
    ..moveTo(0, -1.5)
    ..quadraticBezierTo(-r * .92, cy + r * .52, -r, cy)
    ..arcToPoint(
      Offset(r, cy),
      radius: Radius.circular(r),
      largeArc: true,
    )
    ..quadraticBezierTo(r * .92, cy + r * .52, 0, -1.5)
    ..close();

  // Bayangan lembut di belakang badan pin supaya garis tepi putih tetap tegas
  // di atas ubin jalan peta yang berwarna terang.
  if (withMapShadow) {
    canvas.drawPath(
      pin.shift(const Offset(0, 2.2)),
      Paint()
        ..color = const Color(0xFF0B1536).withValues(alpha: .26 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.8),
    );
  }

  final light = Color.lerp(color, Colors.white, .28)!.withValues(alpha: alpha);
  final mid = color.withValues(alpha: alpha);
  final dark = Color.lerp(
    color,
    const Color(0xFF0E183B),
    .24,
  )!.withValues(alpha: alpha);
  canvas.drawPath(
    pin,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [light, mid, dark],
        stops: const [0, .55, 1],
      ).createShader(Rect.fromLTWH(-r, -h, r * 2, h)),
  );

  canvas.drawPath(
    pin,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active
          ? (size * .082).clamp(2.2, 3.2)
          : (size * .068).clamp(1.6, 2.4)
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: .96 * alpha),
  );

  // Kilau kapsul kecil di kiri atas kepala pin
  canvas.save();
  canvas.translate(-r * .36, cy - r * .36);
  canvas.rotate(-.48);
  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: r * .42, height: r * .20),
    Paint()..color = Colors.white.withValues(alpha: .44 * alpha),
  );
  canvas.restore();

  // Simbol kategori putih di tengah kepala pin
  paintCategoryPinSymbol(canvas, Offset(0, cy), r * .48, categoryKey, alpha);

  canvas.restore();
}

/// Simbol kategori sederhana berwarna putih di bagian tengah kepala pin chibi.
void paintCategoryPinSymbol(
  Canvas canvas,
  Offset c,
  double sr,
  String key,
  double alpha,
) {
  final whiteStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = (sr * .28).clamp(1.3, 2.2)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Colors.white.withValues(alpha: .97 * alpha);
  final whiteFill = Paint()
    ..color = Colors.white.withValues(alpha: .97 * alpha);

  switch (key) {
    case 'kuliner':
      canvas.drawArc(
        Rect.fromCenter(
          center: c.translate(0, sr * .05),
          width: sr * 1.6,
          height: sr * 1.4,
        ),
        0,
        math.pi,
        true,
        whiteFill,
      );
      canvas.drawLine(
        c.translate(-sr * .85, sr * .05),
        c.translate(sr * .85, sr * .05),
        whiteStroke,
      );
    case 'kafe':
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromCenter(
            center: c.translate(-sr * .06, sr * .12),
            width: sr * 1.15,
            height: sr * 1.1,
          ),
          bottomLeft: Radius.circular(sr * .45),
          bottomRight: Radius.circular(sr * .45),
        ),
        whiteFill,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: c.translate(sr * .62, sr * .08),
          width: sr * .55,
          height: sr * .55,
        ),
        -math.pi / 2,
        math.pi,
        false,
        whiteStroke,
      );
    case 'destinasi':
      final m = Path()
        ..moveTo(c.dx - sr * .85, c.dy + sr * .62)
        ..lineTo(c.dx - sr * .15, c.dy - sr * .55)
        ..lineTo(c.dx + sr * .25, c.dy + sr * .15)
        ..lineTo(c.dx + sr * .50, c.dy - sr * .18)
        ..lineTo(c.dx + sr * .90, c.dy + sr * .62)
        ..close();
      canvas.drawPath(m, whiteFill);
    case 'olahraga':
      canvas.drawCircle(c, sr * .78, whiteStroke);
      canvas.drawCircle(c, sr * .24, whiteFill);
    case 'belanja':
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: c.translate(0, sr * .18),
            width: sr * 1.25,
            height: sr * 1.1,
          ),
          Radius.circular(sr * .22),
        ),
        whiteFill,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: c.translate(0, -sr * .35),
          width: sr * .72,
          height: sr * .65,
        ),
        math.pi,
        math.pi,
        false,
        whiteStroke,
      );
    case 'menginap':
      final h = Path()
        ..moveTo(c.dx - sr * .78, c.dy - sr * .05)
        ..lineTo(c.dx, c.dy - sr * .78)
        ..lineTo(c.dx + sr * .78, c.dy - sr * .05)
        ..lineTo(c.dx + sr * .56, c.dy - sr * .05)
        ..lineTo(c.dx + sr * .56, c.dy + sr * .68)
        ..lineTo(c.dx - sr * .56, c.dy + sr * .68)
        ..lineTo(c.dx - sr * .56, c.dy - sr * .05)
        ..close();
      canvas.drawPath(h, whiteFill);
    case 'pin':
      canvas.drawCircle(c, sr * .46, whiteFill);
    default:
      final star = Path()
        ..moveTo(c.dx, c.dy - sr * .88)
        ..quadraticBezierTo(
          c.dx + sr * .22,
          c.dy - sr * .22,
          c.dx + sr * .88,
          c.dy,
        )
        ..quadraticBezierTo(
          c.dx + sr * .22,
          c.dy + sr * .22,
          c.dx,
          c.dy + sr * .88,
        )
        ..quadraticBezierTo(
          c.dx - sr * .22,
          c.dy + sr * .22,
          c.dx - sr * .88,
          c.dy,
        )
        ..quadraticBezierTo(
          c.dx - sr * .22,
          c.dy - sr * .22,
          c.dx,
          c.dy - sr * .88,
        )
        ..close();
      canvas.drawPath(star, whiteFill);
  }
}

/// Widget pin peta 3D chibi Spots untuk dipakai pada `Marker` `FlutterMap`
/// dengan `alignment: Alignment.topCenter` (ujung lancip berada tepat di bawah
/// tengah kotak widget).
class SpotsMapPin extends StatelessWidget {
  const SpotsMapPin({
    super.key,
    required this.categoryKey,
    required this.color,
    this.size = 42,
    this.active = false,
  });

  final String categoryKey;
  final Color color;
  final double size;
  final bool active;

  /// Lebar kotak Marker yang disarankan untuk ukuran pin [size].
  static double markerWidth(double size) => size * 1.24;

  /// Tinggi kotak Marker yang disarankan untuk ukuran pin [size].
  static double markerHeight(double size) => size * 1.28;

  @override
  Widget build(BuildContext context) {
    final w = markerWidth(size);
    final h = markerHeight(size);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(w, h),
        painter: _SpotsMapPinPainter(
          categoryKey: categoryKey,
          color: color,
          pinSize: size,
          active: active,
        ),
      ),
    );
  }
}

class _SpotsMapPinPainter extends CustomPainter {
  const _SpotsMapPinPainter({
    required this.categoryKey,
    required this.color,
    required this.pinSize,
    required this.active,
  });

  final String categoryKey;
  final Color color;
  final double pinSize;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    paintChibiPin(
      canvas: canvas,
      anchor: Offset(size.width * .5, size.height - 2.0),
      size: pinSize,
      color: color,
      categoryKey: categoryKey,
      active: active,
      withMapShadow: true,
    );
  }

  @override
  bool shouldRepaint(_SpotsMapPinPainter old) =>
      old.categoryKey != categoryKey ||
      old.color != color ||
      old.pinSize != pinSize ||
      old.active != active;
}

/// Lapisan label nama tempat bergaya kartografi di atas `FlutterMap`:
/// mengelompokkan postingan dari tempat yang sama menjadi 1 label saja, serta
/// menghindari tabrakan dengan seluruh pin, titik GPS pengguna, dan label lain.
class SpotsMapLabelsLayer extends StatelessWidget {
  const SpotsMapLabelsLayer({
    super.key,
    required this.spots,
    this.focusedIndex = -1,
    this.userPoint,
    this.pinSize = 42,
    this.activeScale = 1.14,
    this.topInset = 8,
    this.bottomInset = 24,
  });

  final List<Spot> spots;
  final int focusedIndex;
  final LatLng? userPoint;
  final double pinSize, activeScale, topInset, bottomInset;

  @override
  Widget build(BuildContext context) {
    if (spots.isEmpty) return const SizedBox.shrink();
    final camera = MapCamera.of(context);
    final viewSize = camera.nonRotatedSize;
    if (!viewSize.width.isFinite ||
        !viewSize.height.isFinite ||
        viewSize.isEmpty) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: CustomPaint(
        size: viewSize,
        painter: _SpotsMapLabelsPainter(
          camera: camera,
          spots: spots,
          focusedIndex: focusedIndex,
          userPoint: userPoint,
          pinSize: pinSize,
          activeScale: activeScale,
          topInset: topInset,
          bottomInset: bottomInset,
        ),
      ),
    );
  }
}

class _SpotsMapLabelsPainter extends CustomPainter {
  const _SpotsMapLabelsPainter({
    required this.camera,
    required this.spots,
    required this.focusedIndex,
    required this.userPoint,
    required this.pinSize,
    required this.activeScale,
    required this.topInset,
    required this.bottomInset,
  });

  final MapCamera camera;
  final List<Spot> spots;
  final int focusedIndex;
  final LatLng? userPoint;
  final double pinSize, activeScale, topInset, bottomInset;

  @override
  void paint(Canvas canvas, Size size) {
    final safe = Rect.fromLTRB(
      8.0,
      math.max(8.0, topInset),
      math.max(8.0, size.width - 8.0),
      math.max(math.max(8.0, topInset), size.height - bottomInset),
    );
    if (safe.width < 40 || safe.height < 24) return;

    final viewport = Offset.zero & size;
    final groups = groupSpotsByPlace(spots);
    final obstacles = <Rect>[];

    // Hindari menimpa titik lokasi biru pengguna (_MeDot)
    final me = userPoint;
    if (me != null && me.latitude.isFinite && me.longitude.isFinite) {
      final mePos = camera.latLngToScreenOffset(me);
      final meRect = Rect.fromCircle(center: mePos, radius: 13.0);
      if (viewport.inflate(24).overlaps(meRect)) {
        obstacles.add(meRect);
      }
    }

    final activeGroups = <MapPlaceGroup>[];
    final idleGroups = <MapPlaceGroup>[];
    for (final g in groups) {
      if (g.isActive(focusedIndex)) {
        activeGroups.add(g);
      } else {
        idleGroups.add(g);
      }
    }
    final orderedGroups = [...activeGroups, ...idleGroups];

    final projected = <MapPlaceGroup, (Spot rep, Offset tip, Rect pinRect)>{};
    for (final g in orderedGroups) {
      final rep = g.representative(spots, focusedIndex);
      final active = g.isActive(focusedIndex);
      final tip = camera.latLngToScreenOffset(LatLng(rep.lat, rep.lng));
      final scale = active ? activeScale : 1.0;
      final pRect = chibiPinBounds(tipAnchor: tip, size: pinSize * scale);
      if (!viewport.inflate(48).overlaps(pRect)) continue;
      obstacles.add(pRect);
      projected[g] = (rep, tip, pRect);
    }

    final requests = <PinLabelRequest>[];
    for (final g in orderedGroups) {
      final entry = projected[g];
      if (entry == null) continue;
      final (rep, tip, pRect) = entry;
      final cat = categoryOf(rep.category);
      requests.add(
        PinLabelRequest(
          tipAnchor: tip,
          pinRect: pRect,
          color: cat.color,
          label: rep.title,
          active: g.isActive(focusedIndex),
        ),
      );
    }

    final placed = solveCartographicMapLabels(
      safeBounds: safe,
      requests: requests,
      obstacles: obstacles,
    );
    paintCartographicMapLabels(canvas, placed);
  }

  @override
  bool shouldRepaint(_SpotsMapLabelsPainter old) =>
      old.camera != camera ||
      old.spots != spots ||
      old.focusedIndex != focusedIndex ||
      old.userPoint != userPoint ||
      old.pinSize != pinSize ||
      old.topInset != topInset ||
      old.bottomInset != bottomInset;
}
