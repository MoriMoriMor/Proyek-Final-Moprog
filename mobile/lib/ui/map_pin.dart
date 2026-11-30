import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../spot.dart';
import 'theme.dart';

/// Permintaan penempatan label nama lokasi untuk satu pin.
class PinLabelRequest {
  const PinLabelRequest({
    required this.tipAnchor,
    required this.pinRect,
    required this.color,
    required this.label,
    this.alpha = 1.0,
  });

  final Offset tipAnchor;
  final Rect pinRect;
  final Color color;
  final String label;
  final double alpha;
}

/// Hasil penempatan label pin yang sudah dijamin bebas tabrakan dengan semua
/// pin maupun label lain.
class PlacedPinLabel {
  const PlacedPinLabel({
    required this.rect,
    required this.color,
    required this.label,
    required this.alpha,
    required this.textPainter,
    required this.dotSize,
    required this.padH,
    required this.gap,
  });

  final Rect rect;
  final Color color;
  final String label;
  final double alpha;
  final TextPainter textPainter;
  final double dotSize, padH, gap;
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

/// Tempatkan label nama lokasi di sekitar pin (bawah, atas, kanan, kiri)
/// dengan jaminan tidak pernah menimpa badan pin mana pun ataupun label lain.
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

  const dotSize = 6.0;
  const padH = 7.5;
  const padV = 3.5;
  const gap = 5.0;

  final placed = <PlacedPinLabel>[];
  final placedRects = <Rect>[];

  for (final req in requests) {
    final text = req.label.trim();
    if (text.isEmpty || req.alpha <= 0.05) continue;

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontBody,
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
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

    // Urutan kandidat posisi di sekeliling pin:
    // 1) Tepat di bawah ujung pin
    // 2) Tepat di atas kepala pin
    // 3) Di kanan kepala pin
    // 4) Di kiri kepala pin
    // 5) Geser sedikit kiri/kanan di bawah atau atas bila terhalang tipis
    final candidates = <Rect>[
      Rect.fromLTWH(cx - pillW * .5, pRect.bottom + 3.5, pillW, pillH),
      Rect.fromLTWH(cx - pillW * .5, pRect.top - pillH - 4.0, pillW, pillH),
      Rect.fromLTWH(pRect.right + 4.5, headCy - pillH * .5, pillW, pillH),
      Rect.fromLTWH(
        pRect.left - 4.5 - pillW,
        headCy - pillH * .5,
        pillW,
        pillH,
      ),
      Rect.fromLTWH(cx - pillW * .5 - 14.0, pRect.bottom + 3.5, pillW, pillH),
      Rect.fromLTWH(cx - pillW * .5 + 14.0, pRect.bottom + 3.5, pillW, pillH),
      Rect.fromLTWH(
        cx - pillW * .5 - 14.0,
        pRect.top - pillH - 4.0,
        pillW,
        pillH,
      ),
      Rect.fromLTWH(
        cx - pillW * .5 + 14.0,
        pRect.top - pillH - 4.0,
        pillW,
        pillH,
      ),
    ];

    Rect? chosen;
    for (final cand in candidates) {
      if (cand.left < safeBounds.left ||
          cand.right > safeBounds.right ||
          cand.top < safeBounds.top ||
          cand.bottom > safeBounds.bottom) {
        continue;
      }
      final paddedForPins = cand.inflate(pinClearance);
      if (pinObstacles.any((pin) => pin.overlaps(paddedForPins))) {
        continue;
      }
      final paddedForLabels = cand.inflate(labelClearance);
      if (placedRects.any((other) => other.overlaps(paddedForLabels))) {
        continue;
      }
      chosen = cand;
      break;
    }

    if (chosen == null) continue;
    placedRects.add(chosen);
    placed.add(
      PlacedPinLabel(
        rect: chosen,
        color: req.color,
        label: text,
        alpha: req.alpha,
        textPainter: tp,
        dotSize: dotSize,
        padH: padH,
        gap: gap,
      ),
    );
  }

  return placed;
}

/// Gambar kapsul label putih dengan titik warna kategori (`[ ● Nama ]`).
void paintPlacedPinLabels(Canvas canvas, List<PlacedPinLabel> labels) {
  for (final item in labels) {
    final rect = item.rect;
    final alpha = item.alpha;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(99));

    canvas.drawRRect(
      rrect.shift(const Offset(0, 2)),
      Paint()..color = const Color(0xFF06102B).withValues(alpha: .22 * alpha),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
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

/// Lapisan label nama spot di atas `FlutterMap` yang otomatis memproyeksikan
/// posisi layar setiap pin saat peta digeser/di-zoom dan menjamin label tidak
/// pernah menimpa pin mana pun atau label lain.
class SpotsMapLabelsLayer extends StatelessWidget {
  const SpotsMapLabelsLayer({
    super.key,
    required this.spots,
    this.focusedIndex = -1,
    this.pinSize = 42,
    this.activeScale = 1.14,
    this.topInset = 8,
    this.bottomInset = 24,
  });

  final List<Spot> spots;
  final int focusedIndex;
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
    required this.pinSize,
    required this.activeScale,
    required this.topInset,
    required this.bottomInset,
  });

  final MapCamera camera;
  final List<Spot> spots;
  final int focusedIndex;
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
    final obstacles = <Rect>[];
    final orderedIndices = <int>[
      if (focusedIndex >= 0 && focusedIndex < spots.length) focusedIndex,
      for (var i = 0; i < spots.length; i++)
        if (i != focusedIndex) i,
    ];

    final projected = <int, (Offset tip, Rect pinRect)>{};
    for (var i = 0; i < spots.length; i++) {
      final s = spots[i];
      if (!s.lat.isFinite || !s.lng.isFinite) continue;
      final tip = camera.latLngToScreenOffset(LatLng(s.lat, s.lng));
      final scale = i == focusedIndex ? activeScale : 1.0;
      final pRect = chibiPinBounds(tipAnchor: tip, size: pinSize * scale);
      if (!viewport.inflate(48).overlaps(pRect)) continue;
      obstacles.add(pRect);
      projected[i] = (tip, pRect);
    }

    final requests = <PinLabelRequest>[];
    for (final idx in orderedIndices) {
      final entry = projected[idx];
      if (entry == null) continue;
      final spot = spots[idx];
      final cat = categoryOf(spot.category);
      requests.add(
        PinLabelRequest(
          tipAnchor: entry.$1,
          pinRect: entry.$2,
          color: cat.color,
          label: spot.title,
        ),
      );
    }

    final placed = solvePinLabels(
      safeBounds: safe,
      requests: requests,
      pinObstacles: obstacles,
      fontSize: 11.5,
      maxTextWidth: 132.0,
    );
    paintPlacedPinLabels(canvas, placed);
  }

  @override
  bool shouldRepaint(_SpotsMapLabelsPainter old) =>
      old.camera != camera ||
      old.spots != spots ||
      old.focusedIndex != focusedIndex ||
      old.pinSize != pinSize ||
      old.topInset != topInset ||
      old.bottomInset != bottomInset;
}
