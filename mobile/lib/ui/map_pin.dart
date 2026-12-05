import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../spot.dart';
import '../spots_repository.dart';
import 'motion.dart';
import 'spot_icons.dart';
import 'theme.dart';
import 'widgets.dart';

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
    this.expandedSpotId,
    this.userPoint,
    this.pinSize = 42,
    this.activeScale = 1.14,
    this.topInset = 8,
    this.bottomInset = 24,
    this.bundleMaxZoom = kMapBundleMaxZoom,
  });

  final List<Spot> spots;
  final int focusedIndex;
  final String? expandedSpotId;
  final LatLng? userPoint;
  final double pinSize, activeScale, topInset, bottomInset, bundleMaxZoom;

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
          expandedSpotId: expandedSpotId,
          userPoint: userPoint,
          pinSize: pinSize,
          activeScale: activeScale,
          topInset: topInset,
          bottomInset: bottomInset,
          bundleMaxZoom: bundleMaxZoom,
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
    required this.expandedSpotId,
    required this.userPoint,
    required this.pinSize,
    required this.activeScale,
    required this.topInset,
    required this.bottomInset,
    required this.bundleMaxZoom,
  });

  final MapCamera camera;
  final List<Spot> spots;
  final int focusedIndex;
  final String? expandedSpotId;
  final LatLng? userPoint;
  final double pinSize, activeScale, topInset, bottomInset, bundleMaxZoom;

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
    final layout = computeMapPinLayout(
      spots: spots,
      zoom: camera.zoom,
      bundleMaxZoom: bundleMaxZoom,
      project: (p) => camera.projectAtZoom(p, camera.zoom),
      unproject: (px) => camera.unprojectAtZoom(px, camera.zoom),
      minWidthPx: SpotsMapPin.markerWidth(pinSize) + 8.0,
      minHeightPx: SpotsMapPin.markerHeight(pinSize) + 8.0,
      focusedIndex: focusedIndex,
      expandedSpotId: expandedSpotId,
      viewportSize: size,
      viewportOrigin: camera.pixelOrigin,
    );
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

    final orderedItems = [
      for (final item in layout.items)
        if (item.isActive(focusedIndex)) item,
      for (final item in layout.items)
        if (!item.isActive(focusedIndex)) item,
    ];

    final bundleR = _bundleVisualDiameter(pinSize) * .5 + 4.0;
    final projected = <(SpotsClusterItem item, Offset pos, Rect rect)>[];
    for (final item in orderedItems) {
      final pos = camera.latLngToScreenOffset(item.anchor);
      final active = item.isActive(focusedIndex);
      final rect = item.isBundle
          ? Rect.fromCircle(center: pos, radius: bundleR)
          : chibiPinBounds(
              tipAnchor: pos,
              size: pinSize * (active ? activeScale : 1.0),
            );
      if (!viewport.inflate(48).overlaps(rect)) continue;
      obstacles.add(rect);
      if (item.isCluster && !item.isBundle) {
        // Sisihkan ruang lencana angka di kanan atas pin agar tidak tertutup label.
        obstacles.add(
          Rect.fromLTWH(rect.right - 10, rect.top - 6, 22, 22),
        );
      }
      projected.add((item, pos, rect));
    }

    final requests = <PinLabelRequest>[];
    for (final (item, pos, rect) in projected) {
      final rep = item.representative;
      final cat = categoryOf(rep.category);
      final String labelText;
      if (item.isBundle) {
        final area = bundleAreaLabel([
          for (final g in item.groups) spots[g.indices.first],
        ]);
        labelText = area.isEmpty ? '${item.placeCount} tempat' : area;
      } else if (item.isCluster) {
        labelText = '${formatPlaceLabel(rep.title)} (+${item.placeCount - 1})';
      } else {
        labelText = rep.title;
      }
      requests.add(
        PinLabelRequest(
          tipAnchor: pos,
          pinRect: rect,
          color: item.isBundle ? piko : cat.color,
          label: labelText,
          active: item.isActive(focusedIndex),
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
      old.expandedSpotId != expandedSpotId ||
      old.userPoint != userPoint ||
      old.pinSize != pinSize ||
      old.topInset != topInset ||
      old.bottomInset != bottomInset ||
      old.bundleMaxZoom != bundleMaxZoom;
}

/// Batas zoom: di bawah nilai ini peta menampilkan bundle per kecamatan/area,
/// sedangkan di atas atau sama dengan nilai ini menampilkan pin lokasi.
const kMapBundleMaxZoom = 13.0;

double _bundleVisualDiameter(double pinSize) =>
    math.max(54.0, math.min(SpotsMapPin.markerWidth(pinSize) + 8.0, 62.0));

/// Nama area ringkas untuk satu bundle kecamatan/kota.
String bundleAreaLabel(List<Spot> places) {
  final cities = <String>{};
  for (final s in places) {
    final c = formatPlaceLabel(s.city);
    if (c.isNotEmpty) cities.add(c);
  }
  if (cities.isEmpty) return '';
  if (cities.length == 1) return cities.first;
  return '${cities.first} +${cities.length - 1}';
}

String _districtBucketKey(Spot s, double zoom) {
  // Skala sel geografis kira-kira setara kecamatan (~3.3 km) saat zoom 10.5-12.9,
  // dan melebar di zoom kota/pulau.
  final step = zoom >= 10.5
      ? 0.032
      : zoom >= 8.5
      ? 0.12
      : 0.45;
  final latCell = (s.lat / step).floor();
  final lngCell = (s.lng / step).floor();
  final cityKey = zoom >= 10.5 ? normalizePlaceKey(s.city) : '';
  return '$cityKey|$latCell|$lngCell';
}

/// Satu elemen tata letak peta setelah pengelompokan kecamatan atau lokasi:
/// - `isBundle == true` saat zoom jauh untuk kelompok per kecamatan/area
/// - `isCluster == true && isBundle == false` saat zoom dekat tetapi >1 tempat sangat berdekatan (1 ikon + badge angka)
/// - `isCluster == false` untuk 1 pin lokasi tunggal
class SpotsClusterItem {
  const SpotsClusterItem({
    required this.groups,
    required this.representative,
    required this.anchor,
    required this.center,
    this.isBundle = false,
    this.isSpiderfied = false,
  });

  final List<MapPlaceGroup> groups;
  final Spot representative;
  final LatLng anchor;
  final LatLng center;
  final bool isBundle;
  final bool isSpiderfied;

  bool get isCluster => groups.length > 1;
  int get placeCount => groups.length;
  MapPlaceGroup get primaryGroup => groups.first;
  bool isActive(int focusedIndex) =>
      focusedIndex >= 0 && groups.any((g) => g.isActive(focusedIndex));
}

class SpotsPinLayout {
  const SpotsPinLayout({required this.items, required this.spiderLines});

  final List<SpotsClusterItem> items;
  final List<(LatLng, LatLng)> spiderLines;
}

class _PinClusterAcc {
  _PinClusterAcc({
    required MapPlaceGroup group,
    required Spot rep,
    required Offset pixel,
  }) : groups = [group],
       reps = [rep],
       sumPx = pixel,
       seedPx = pixel;

  final List<MapPlaceGroup> groups;
  final List<Spot> reps;
  Offset sumPx;
  Offset seedPx;

  int get count => groups.length;
  Offset get centroid => sumPx / count.toDouble();

  void add(MapPlaceGroup g, Spot rep, Offset p) {
    groups.add(g);
    reps.add(rep);
    sumPx += p;
  }

  void mergeFrom(_PinClusterAcc other) {
    groups.addAll(other.groups);
    reps.addAll(other.reps);
    sumPx += other.sumPx;
  }
}

bool _boxesOverlap(Offset a, Offset b, double minW, double minH) =>
    (a.dx - b.dx).abs() < minW && (a.dy - b.dy).abs() < minH;

/// Mengelompokkan grup tempat yang jarak layarnya kurang dari
/// [minWidthPx] x [minHeightPx] agar pin tidak pernah saling menimpa, bahkan
/// saat jumlah spot sangat banyak.
SpotsPinLayout computeMapPinLayout({
  required List<Spot> spots,
  required Offset Function(LatLng point) project,
  required LatLng Function(Offset pixel) unproject,
  double zoom = 14.0,
  double bundleMaxZoom = kMapBundleMaxZoom,
  double minWidthPx = 62.0,
  double minHeightPx = 64.0,
  int focusedIndex = -1,
  String? expandedSpotId,
  int maxSpiderfyCount = 10,
  Size viewportSize = Size.zero,
  Offset viewportOrigin = Offset.zero,
}) {
  final placeGroups = groupSpotsByPlace(spots);
  if (placeGroups.isEmpty) {
    return const SpotsPinLayout(items: [], spiderLines: []);
  }

  final isBundleZoom = zoom < bundleMaxZoom;
  final spacingW = isBundleZoom ? math.max(minWidthPx, 78.0) : minWidthPx;
  final spacingH = isBundleZoom ? math.max(minHeightPx, 78.0) : minHeightPx;

  final clusters = <_PinClusterAcc>[];
  if (isBundleZoom) {
    final byDistrict = <String, _PinClusterAcc>{};
    for (final group in placeGroups) {
      final rep = group.representative(spots, focusedIndex);
      final pt = project(LatLng(rep.lat, rep.lng));
      final key = _districtBucketKey(rep, zoom);
      final existing = byDistrict[key];
      if (existing != null) {
        existing.add(group, rep, pt);
      } else {
        final created = _PinClusterAcc(group: group, rep: rep, pixel: pt);
        byDistrict[key] = created;
        clusters.add(created);
      }
    }
  } else {
    final grid = <(int, int), List<_PinClusterAcc>>{};
    for (final group in placeGroups) {
      final rep = group.representative(spots, focusedIndex);
      final pt = project(LatLng(rep.lat, rep.lng));
      final gx = (pt.dx / spacingW).floor();
      final gy = (pt.dy / spacingH).floor();

      _PinClusterAcc? hit;
      var bestD2 = double.infinity;
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final bucket = grid[(gx + dx, gy + dy)];
          if (bucket == null) continue;
          for (final acc in bucket) {
            if (!_boxesOverlap(pt, acc.seedPx, spacingW, spacingH)) {
              continue;
            }
            final d2 = (pt - acc.seedPx).distanceSquared;
            if (d2 < bestD2) {
              bestD2 = d2;
              hit = acc;
            }
          }
        }
      }

      if (hit != null) {
        hit.add(group, rep, pt);
      } else {
        final created = _PinClusterAcc(group: group, rep: rep, pixel: pt);
        clusters.add(created);
        grid.putIfAbsent((gx, gy), () => []).add(created);
      }
    }
  }

  // Pass lanjutan berdasar centroid agar tidak ada dua pin/bundle yang bersinggungan.
  var current = clusters;
  for (var pass = 0; pass < 4; pass++) {
    final nextGrid = <(int, int), List<_PinClusterAcc>>{};
    final next = <_PinClusterAcc>[];
    var merged = false;

    for (final g in current) {
      final c = g.centroid;
      final gx = (c.dx / spacingW).floor();
      final gy = (c.dy / spacingH).floor();

      _PinClusterAcc? hit;
      var bestD2 = double.infinity;
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final bucket = nextGrid[(gx + dx, gy + dy)];
          if (bucket == null) continue;
          for (final h in bucket) {
            final hc = h.centroid;
            if (!_boxesOverlap(c, hc, spacingW, spacingH)) continue;
            final d2 = (c - hc).distanceSquared;
            if (d2 < bestD2) {
              bestD2 = d2;
              hit = h;
            }
          }
        }
      }

      if (hit != null) {
        hit.mergeFrom(g);
        merged = true;
      } else {
        next.add(g);
        nextGrid.putIfAbsent((gx, gy), () => []).add(g);
      }
    }

    current = next;
    if (!merged) break;
  }

  _PinClusterAcc? toSpiderfy;
  final nonExpandedCentroids = <Offset>[];
  for (final g in current) {
    if (!isBundleZoom &&
        expandedSpotId != null &&
        g.count > 1 &&
        g.count <= maxSpiderfyCount &&
        g.reps.any((r) => r.id == expandedSpotId)) {
      toSpiderfy = g;
    } else {
      nonExpandedCentroids.add(g.centroid);
    }
  }

  bool inViewport(Offset px) {
    if (viewportSize.isEmpty) return true;
    final sx = px.dx - viewportOrigin.dx;
    final sy = px.dy - viewportOrigin.dy;
    const pad = 140.0;
    return sx >= -pad &&
        sx <= viewportSize.width + pad &&
        sy >= -pad &&
        sy <= viewportSize.height + pad;
  }

  final items = <SpotsClusterItem>[];
  final spiderLines = <(LatLng, LatLng)>[];

  for (final g in current) {
    if (identical(g, toSpiderfy)) {
      final centerPx = g.centroid;
      final centerLatLng = unproject(centerPx);
      final offsets = _spiderOffsets(
        centerPx,
        g.count,
        nonExpandedCentroids,
        spacingW + 1.0,
        spacingH + 1.0,
      );
      for (var j = 0; j < g.count; j++) {
        final pinPx = offsets[j];
        if (!inViewport(pinPx) && !inViewport(centerPx)) continue;
        final pinLatLng = unproject(pinPx);
        spiderLines.add((centerLatLng, pinLatLng));
        items.add(
          SpotsClusterItem(
            groups: [g.groups[j]],
            representative: g.reps[j],
            anchor: pinLatLng,
            center: centerLatLng,
            isSpiderfied: true,
          ),
        );
      }
      continue;
    }

    final cPx = g.centroid;
    if (!inViewport(cPx)) continue;
    final rep = g.count == 1
        ? g.reps.first
        : g.groups
            .firstWhere(
              (gr) => gr.isActive(focusedIndex),
              orElse: () => g.groups.first,
            )
            .representative(spots, focusedIndex);
    final pos = g.count == 1
        ? LatLng(g.reps.first.lat, g.reps.first.lng)
        : unproject(cPx);
    items.add(
      SpotsClusterItem(
        groups: List.unmodifiable(g.groups),
        representative: rep,
        anchor: pos,
        center: pos,
        isBundle: isBundleZoom && g.count > 1,
      ),
    );
  }

  return SpotsPinLayout(items: items, spiderLines: spiderLines);
}

List<Offset> _ringPoints(
  Offset center,
  double radius,
  int count,
  double start,
) => [
  for (var j = 0; j < count; j++)
    center +
        Offset(
          math.cos(start + (2 * math.pi * j) / count) * radius,
          math.sin(start + (2 * math.pi * j) / count) * radius,
        ),
];

bool _anySelfOverlap(List<Offset> pts, double minW, double minH) {
  for (var a = 0; a < pts.length; a++) {
    for (var b = a + 1; b < pts.length; b++) {
      if (_boxesOverlap(pts[a], pts[b], minW, minH)) return true;
    }
  }
  return false;
}

List<Offset> _spiderOffsets(
  Offset center,
  int count,
  List<Offset> others,
  double minW,
  double minH,
) {
  List<Offset> buildForAngle(double start) {
    if (count <= 6) {
      var r = 52.0;
      for (var step = 0; step < 30; step++) {
        final pts = _ringPoints(center, r, count, start);
        if (!_anySelfOverlap(pts, minW, minH)) return pts;
        r += 4.0;
      }
      return _ringPoints(center, r, count, start);
    }

    const innerCount = 4;
    final outerCount = count - innerCount;
    var r1 = 56.0;
    while (_anySelfOverlap(
          _ringPoints(center, r1, innerCount, start),
          minW,
          minH,
        ) &&
        r1 < 160) {
      r1 += 4.0;
    }
    final inner = _ringPoints(center, r1, innerCount, start);
    var r2 = r1 + math.max(minW, minH) * 0.9;
    for (var step = 0; step < 35; step++) {
      final outer = _ringPoints(
        center,
        r2,
        outerCount,
        start + math.pi / outerCount,
      );
      final combined = [...inner, ...outer];
      if (!_anySelfOverlap(combined, minW, minH)) return combined;
      r2 += 4.0;
    }
    return [
      ...inner,
      ..._ringPoints(center, r2, outerCount, start + math.pi / outerCount),
    ];
  }

  var best = buildForAngle(-math.pi / 2);
  if (others.isEmpty) return best;

  var bestHits = 1 << 20;
  for (var step = 0; step < 8; step++) {
    final pts = buildForAngle(-math.pi / 2 + (step * math.pi) / 8);
    var hits = 0;
    for (final p in pts) {
      for (final o in others) {
        if (_boxesOverlap(p, o, minW, minH)) hits++;
      }
    }
    if (hits < bestHits) {
      bestHits = hits;
      best = pts;
      if (hits == 0) break;
    }
  }
  return best;
}

/// Layer pin peta anti-tumpuk (clustering otomatis + spiderfy + sheet daftar).
class SpotsClusterPinsLayer extends StatelessWidget {
  const SpotsClusterPinsLayer({
    super.key,
    required this.spots,
    required this.mapController,
    required this.onSelectGroup,
    required this.singleBuilder,
    this.repo,
    this.pinSize = 44.0,
    this.focusedIndex = -1,
    this.expandedSpotId,
    this.onExpandedChanged,
    this.bundleMaxZoom = kMapBundleMaxZoom,
    this.maxZoom = 17.5,
    this.maxSpiderfyCount = 10,
  });

  final List<Spot> spots;
  final MapController mapController;
  final SpotsRepository? repo;
  final void Function(MapPlaceGroup group, Spot spot) onSelectGroup;
  final Widget Function(
    BuildContext context,
    MapPlaceGroup group,
    Spot spot,
    bool active,
  )
  singleBuilder;
  final double pinSize;
  final int focusedIndex;
  final String? expandedSpotId;
  final ValueChanged<String?>? onExpandedChanged;
  final double bundleMaxZoom;
  final double maxZoom;
  final int maxSpiderfyCount;

  @override
  Widget build(BuildContext context) {
    if (spots.isEmpty) return const SizedBox.shrink();
    final camera = MapCamera.of(context);
    final minW = SpotsMapPin.markerWidth(pinSize) + 8.0;
    final minH = SpotsMapPin.markerHeight(pinSize) + 8.0;

    final layout = computeMapPinLayout(
      spots: spots,
      zoom: camera.zoom,
      bundleMaxZoom: bundleMaxZoom,
      project: (p) => camera.projectAtZoom(p, camera.zoom),
      unproject: (px) => camera.unprojectAtZoom(px, camera.zoom),
      minWidthPx: minW,
      minHeightPx: minH,
      focusedIndex: focusedIndex,
      expandedSpotId: expandedSpotId,
      maxSpiderfyCount: maxSpiderfyCount,
      viewportSize: camera.size,
      viewportOrigin: camera.pixelOrigin,
    );

    final ordered = [
      for (final item in layout.items)
        if (!item.isActive(focusedIndex)) item,
      for (final item in layout.items)
        if (item.isActive(focusedIndex)) item,
    ];

    final bundleSize = _bundleVisualDiameter(pinSize) + 28.0;
    final mw = SpotsMapPin.markerWidth(pinSize);
    final mh = SpotsMapPin.markerHeight(pinSize);

    return Stack(
      children: [
        if (layout.spiderLines.isNotEmpty)
          PolylineLayer(
            polylines: [
              for (final pair in layout.spiderLines)
                Polyline(
                  points: [pair.$1, pair.$2],
                  color: ink.withValues(alpha: .42),
                  strokeWidth: 2,
                  pattern: const StrokePattern.dotted(spacingFactor: 1.5),
                ),
            ],
          ),
        MarkerLayer(
          markers: [
            for (final item in ordered)
              if (item.isBundle)
                Marker(
                  point: item.anchor,
                  width: bundleSize,
                  height: bundleSize,
                  alignment: Alignment.center,
                  child: _AnimatedDistrictBundle(
                    count: item.placeCount,
                    diameter: _bundleVisualDiameter(pinSize),
                    active: item.isActive(focusedIndex),
                    areaLabel: bundleAreaLabel([
                      for (final g in item.groups) spots[g.indices.first],
                    ]),
                    previewSpots: [
                      for (final g in item.groups.take(5))
                        spots[g.indices.first],
                    ],
                    repo: repo,
                    onTap: () => _onBundleTap(camera, item),
                  ),
                )
              else if (item.isCluster)
                Marker(
                  point: item.anchor,
                  width: mw + 14.0,
                  height: mh + 8.0,
                  alignment: Alignment.topCenter,
                  child: _CountedLocationPin(
                    count: item.placeCount,
                    onTapBadge: () =>
                        _onClusterTap(context, camera, item, minW, minH),
                    child: singleBuilder(
                      context,
                      item.primaryGroup,
                      item.representative,
                      item.isActive(focusedIndex),
                    ),
                  ),
                )
              else
                Marker(
                  point: item.anchor,
                  width: mw,
                  height: mh,
                  alignment: Alignment.topCenter,
                  child: singleBuilder(
                    context,
                    item.primaryGroup,
                    item.representative,
                    item.isActive(focusedIndex),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  void _onBundleTap(MapCamera camera, SpotsClusterItem item) {
    onExpandedChanged?.call(null);
    final points = [
      for (final g in item.groups)
        LatLng(spots[g.indices.first].lat, spots[g.indices.first].lng),
    ];
    final bounds = LatLngBounds.fromPoints(points);
    final fitted = CameraFit.bounds(
      bounds: bounds,
      padding: const EdgeInsets.all(84),
      maxZoom: 16.0,
    ).fit(camera);

    // Jika hasil fit hanya mencakup area kecamatan kecil, pastikan langsung
    // melewati batas bundleMaxZoom supaya lokasi individunya terbuka.
    final spanLat = (bounds.north - bounds.south).abs();
    final spanLng = (bounds.east - bounds.west).abs();
    final targetZoom = (spanLat <= 0.06 && spanLng <= 0.06)
        ? math.max(fitted.zoom, bundleMaxZoom + 0.6)
        : fitted.zoom;
    mapController.move(fitted.center, targetZoom);
  }

  void _onClusterTap(
    BuildContext context,
    MapCamera camera,
    SpotsClusterItem item,
    double minW,
    double minH,
  ) {
    final points = [
      for (final g in item.groups)
        LatLng(spots[g.indices.first].lat, spots[g.indices.first].lng),
    ];

    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    for (final p in points) {
      final px = camera.projectAtZoom(p, maxZoom);
      if (px.dx < minX) minX = px.dx;
      if (px.dx > maxX) maxX = px.dx;
      if (px.dy < minY) minY = px.dy;
      if (px.dy > maxY) maxY = px.dy;
    }
    final separableByZoom =
        camera.zoom < maxZoom - 0.1 &&
        ((maxX - minX) >= minW * 0.85 || (maxY - minY) >= minH * 0.85);

    if (separableByZoom) {
      onExpandedChanged?.call(null);
      mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(84),
          maxZoom: maxZoom,
        ),
      );
      return;
    }

    if (item.placeCount <= maxSpiderfyCount && onExpandedChanged != null) {
      onExpandedChanged!(item.representative.id);
      mapController.move(
        item.center,
        math.max(camera.zoom, maxZoom - 0.3),
      );
      return;
    }

    showClusterSpotsSheet(
      context,
      spots: spots,
      groups: item.groups,
      onPick: onSelectGroup,
    );
  }
}

/// Pin lokasi tunggal yang ditempeli indikator jumlah tempat berdekatan (mis. `2`)
/// saat beberapa tempat sangat rapat pada mode lokasi.
class _CountedLocationPin extends StatelessWidget {
  const _CountedLocationPin({
    required this.count,
    required this.onTapBadge,
    required this.child,
  });

  final int count;
  final VoidCallback onTapBadge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final badgeText = count > 99 ? '99+' : '$count';
    return Semantics(
      button: true,
      label: '$count tempat berdekatan di titik ini',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTapBadge,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            AbsorbPointer(child: child),
            Positioned(
              top: 0,
              right: 2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white, width: 2.2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x330B1536),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Penanda bundle kecamatan/distrik dengan cincin pelangi bergerak dan cuplikan
/// gambar bergantian dari tempat di dalamnya sebagai petunjuk visual (> 1 tempat).
class _AnimatedDistrictBundle extends StatefulWidget {
  const _AnimatedDistrictBundle({
    required this.count,
    required this.diameter,
    required this.active,
    required this.areaLabel,
    this.previewSpots = const [],
    this.repo,
    required this.onTap,
  });

  final int count;
  final double diameter;
  final bool active;
  final String areaLabel;
  final List<Spot> previewSpots;
  final SpotsRepository? repo;
  final VoidCallback onTap;

  @override
  State<_AnimatedDistrictBundle> createState() =>
      _AnimatedDistrictBundleState();
}

class _AnimatedDistrictBundleState extends State<_AnimatedDistrictBundle>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );

  static String _assetFor(Spot spot) {
    final seed = spot.media.isNotEmpty
        ? spot.media.first.path
        : 'demo:${spot.category}:${spot.id}';
    final hash = seed.hashCode.abs();
    return switch (spot.category) {
      'kuliner' => hash.isEven
          ? 'assets/photos/kuliner.jpg'
          : 'assets/photos/sate.jpg',
      'kafe' => hash.isEven
          ? 'assets/photos/hangout.jpg'
          : 'assets/photos/nongkrong.jpg',
      'belanja' => hash.isEven
          ? 'assets/photos/nongkrong.jpg'
          : 'assets/photos/sate.jpg',
      _ => hash.isEven
          ? 'assets/photos/taman.jpg'
          : 'assets/photos/hangout.jpg',
    };
  }

  Widget _previewThumb(Spot spot) {
    final media = spot.media.isEmpty ? null : spot.media.first;
    final repo = widget.repo;
    if (media != null &&
        !media.path.startsWith('demo:') &&
        media.type != 'video' &&
        repo != null) {
      return SpotImage(
        url: repo.publicMediaUrl(media.path),
        fallback: Image.asset(_assetFor(spot), fit: BoxFit.cover),
      );
    }
    return Image.asset(_assetFor(spot), fit: BoxFit.cover);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context) || !TickerMode.valuesOf(context).enabled) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  static const _rainbow = [
    coral,
    yellow,
    lime,
    mint,
    sky,
    piko,
    grape,
    coral,
  ];

  @override
  Widget build(BuildContext context) {
    final label = widget.count > 99 ? '99+' : '${widget.count}';
    final d = widget.diameter;
    final outer = d + 28.0;
    final semLabel = widget.areaLabel.isEmpty
        ? 'Bundle ${widget.count} tempat'
        : 'Bundle ${widget.areaLabel}, ${widget.count} tempat';
    final previews = widget.previewSpots;

    return Semantics(
      button: true,
      label: semLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: outer,
          height: outer,
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final t = controller.value;
              final wave1 = (t * 2) % 1.0;
              final wave2 = (t * 2 + 0.5) % 1.0;
              final pulse = calm(context)
                  ? 1.0
                  : 1.0 + math.sin(t * 4 * math.pi) * 0.04;
              final tilt = calm(context)
                  ? 0.0
                  : math.sin(t * 4 * math.pi) * 0.065;
              final rainbowColor = _rainbow[(t * (_rainbow.length - 1)).floor() %
                  (_rainbow.length - 1)];

              Widget inside = const ColoredBox(color: piko);
              if (previews.isNotEmpty) {
                final idx = calm(context)
                    ? 0
                    : (t * previews.length).floor() % previews.length;
                final slideFrac = calm(context)
                    ? 0.0
                    : ((t * previews.length) % 1.0) - 0.5;
                inside = AnimatedSwitcher(
                  duration: motionTime(context, const Duration(milliseconds: 420)),
                  child: KeyedSubtree(
                    key: ValueKey('${previews[idx].id}-$idx'),
                    child: Transform.translate(
                      offset: Offset(slideFrac * -6, 0),
                      child: Transform.scale(
                        scale: 1.14,
                        child: _previewThumb(previews[idx]),
                      ),
                    ),
                  ),
                );
              }

              return Stack(
                alignment: Alignment.center,
                children: [
                  _PulseRing(diameter: d, progress: wave1, color: rainbowColor),
                  _PulseRing(diameter: d, progress: wave2, color: rainbowColor),
                  // Tumpukan kartu warna-warni bergerak di belakang sebagai tanda >1 tempat
                  Transform.rotate(
                    angle: -0.15 + tilt,
                    child: Container(
                      width: d * .88,
                      height: d * .88,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [yellow, tomato],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: 0.15 - tilt,
                    child: Container(
                      width: d * .88,
                      height: d * .88,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [mint, sky, grape],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                  Transform.scale(
                    scale: pulse,
                    child: Container(
                      width: d,
                      height: d,
                      padding: EdgeInsets.all(widget.active ? 3.5 : 3.0),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: _rainbow,
                          transform: GradientRotation(
                            calm(context) ? 0 : t * 2 * math.pi,
                          ),
                        ),
                        boxShadow: surfaceShadow,
                      ),
                      child: ClipOval(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            inside,
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0x660B1536),
                              ),
                            ),
                            Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        label,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 16.5,
                                          height: 1,
                                          shadows: [
                                            Shadow(
                                              color: Color(0xAA0B1536),
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Text(
                                        'area',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 8.5,
                                          height: 1.05,
                                          shadows: [
                                            Shadow(
                                              color: Color(0xAA0B1536),
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PulseRing extends StatelessWidget {
  const _PulseRing({
    required this.diameter,
    required this.progress,
    required this.color,
  });

  final double diameter, progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final size = diameter + progress * 26.0;
    final alpha = ((1.0 - progress) * 0.36).clamp(0.0, 1.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: alpha),
          width: 2.5,
        ),
      ),
    );
  }
}

/// Menampilkan daftar tempat di dalam kelompok yang terlalu padat di satu titik.
Future<void> showClusterSpotsSheet(
  BuildContext context, {
  required List<Spot> spots,
  required List<MapPlaceGroup> groups,
  required void Function(MapPlaceGroup group, Spot spot) onPick,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (sheetContext) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * .65,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${groups.length} spot di area ini',
              style: display(24, color: inkOf(sheetContext)),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: groups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, j) {
                  final group = groups[j];
                  final spot = group.representative(spots);
                  final category = categoryOf(spot.category);
                  return Bouncy(
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onPick(group, spot);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: surface2Of(sheetContext),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: lineOf(sheetContext)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: category.color,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: SpotIcon(
                              category.glyph,
                              size: 20,
                              color: Colors.white,
                              tint: false,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  formatPlaceLabel(spot.title),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: title.copyWith(
                                    fontSize: 15,
                                    color: inkOf(sheetContext),
                                  ),
                                ),
                                Text(
                                  group.indices.length > 1
                                      ? '${spot.city} · ${group.indices.length} postingan'
                                      : spot.city,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small.copyWith(
                                    color: mutedOf(sheetContext),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Transform.flip(
                            flipX: true,
                            child: SpotIcon(
                              Glyph.back,
                              size: 16,
                              color: mutedOf(sheetContext),
                              tint: false,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);
