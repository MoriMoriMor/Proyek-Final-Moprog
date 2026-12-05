import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';
import 'piko.dart';
import 'spot_icons.dart';
import 'theme.dart';

/// Permukaan kartu dan bilah apung dengan latar solid yang bersih.
class FrostedSurface extends StatelessWidget {
  const FrostedSurface({
    super.key,
    required this.child,
    this.radius = 24,
    this.sigma = 0,
    this.padding,
    this.dark = false,
    this.fill,
    this.borderColor,
    this.shadows = surfaceShadow,
  });

  final Widget child;
  final double radius, sigma;
  final EdgeInsetsGeometry? padding;
  final bool dark;
  final Color? fill, borderColor;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final useDark = dark || isDark(context);
    final bg = fill ?? (useDark ? darkGlassFill : cardOf(context));
    final rim = borderColor ?? (useDark ? darkGlassBorder : lineOf(context));
    final r = BorderRadius.circular(radius);
    final useBlur = sigma > 0 && !calm(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: r,
        border: Border.all(color: rim, width: 1.2),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: shadows),
      child: ClipRRect(
        borderRadius: r,
        child: useBlur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: box,
              )
            : box,
      ),
    );
  }
}

/// Animasi pemuatan bersih hanya dengan tulisan "spots." dan garis progres halus.
class SpotsLogoLoader extends StatefulWidget {
  const SpotsLogoLoader({super.key, this.compact = false});
  final bool compact;

  @override
  State<SpotsLogoLoader> createState() => _SpotsLogoLoaderState();
}

class _SpotsLogoLoaderState extends State<SpotsLogoLoader>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context) || !TickerMode.valuesOf(context).enabled) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = widget.compact ? 30.0 : 38.0;
    return RepaintBoundary(
      child: Semantics(
        label: 'Memuat Spots',
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final v = Curves.easeInOutSine.transform(controller.value);
            final barX = calm(context) ? 0.0 : (v * 2 - 1) * .74;
            final dotScale = calm(context) ? 1.0 : .9 + v * .22;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'spots',
                      style: display(fontSize, color: inkOf(context), height: 1),
                    ),
                    Padding(
                      padding: EdgeInsets.only(
                        left: 3,
                        bottom: fontSize * .18,
                      ),
                      child: Transform.scale(
                        scale: dotScale,
                        child: Container(
                          width: fontSize * .24,
                          height: fontSize * .24,
                          decoration: const BoxDecoration(
                            color: coral,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: 88,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: blue.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment(barX, 0),
                  child: Container(
                    width: 36,
                    height: 3.5,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(colors: [piko, coral]),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Label kategori berbentuk stiker kaca buram yang rapi di atas foto.
class CategorySticker extends StatelessWidget {
  const CategorySticker(this.category, {super.key, this.tilt = -.02});
  final SpotCategory category;
  final double tilt;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: tilt,
    child: FrostedSurface(
      radius: 15,
      sigma: 14,
      fill: cardOf(context).withValues(alpha: isDark(context) ? .82 : .92),
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SpotIcon(
            category.glyph,
            size: 17,
            color: inkOf(context),
            accent: category.color,
          ),
          const SizedBox(width: 5),
          Text(
            category.label,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 12,
              color: inkOf(context),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Pilihan kategori yang bisa digulir ke samping.
class CategoryRow extends StatelessWidget {
  const CategoryRow({
    super.key,
    required this.selected,
    required this.onSelected,
    this.includeAll = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
  });

  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool includeAll;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final items = [if (includeAll) allCategory, ...spotCategories];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(right: 10, bottom: 6),
              child: _CategoryChip(
                item: item,
                active: selected == item.key,
                onTap: () => onSelected(item.key),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.item,
    required this.active,
    required this.onTap,
  });
  final SpotCategory item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inactiveInk = inkOf(context);
    return Semantics(
      selected: active,
      button: true,
      label: item.label,
      child: Bouncy(
        onTap: onTap,
        child: AnimatedContainer(
          duration: motionTime(context, motionPage),
          curve: easyEaseCurve,
          padding: const EdgeInsets.fromLTRB(12, 11, 16, 11),
          decoration: BoxDecoration(
            color: active ? blue : cardOf(context),
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF62A2FF), Color(0xFF3B76F6)],
                  )
                : null,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: active
                  ? Colors.white.withValues(alpha: .42)
                  : lineOf(context),
              width: 1.3,
            ),
            boxShadow: active
                ? const [
                    BoxShadow(
                      color: Color(0x2E3B76F6),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ]
                : surfaceShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpotIcon(
                item.glyph,
                size: 20,
                color: active ? Colors.white : inactiveInk,
                accent: active ? Colors.white : piko,
                tint: !active,
              ),
              const SizedBox(width: 7),
              Text(
                item.label,
                style: TextStyle(
                  fontWeight: active ? FontWeight.w900 : FontWeight.w800,
                  fontSize: 14,
                  color: active ? Colors.white : inactiveInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Petunjuk singkat isi kategori yang sedang dipilih.
class CategoryHint extends StatelessWidget {
  const CategoryHint(this.category, {super.key});
  final String? category;
  @override
  Widget build(BuildContext context) {
    final hint = category == null ? '' : categoryOf(category!).hint;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: hint.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: ValueKey(hint),
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                hint,
                style: small.copyWith(fontSize: 12.5, color: mutedOf(context)),
              ),
            ),
    );
  }
}

/// Gambar yang hanya ada di memori (dipakai mode demo), dengan kunci `mem:...`.
final memoryImages = <String, Uint8List>{};

/// Ukuran foto tetap selama dimuat, dengan resolusi sesuai layar.
class SpotImage extends StatelessWidget {
  const SpotImage({
    super.key,
    required this.url,
    required this.fallback,
    this.fit = BoxFit.cover,
  });
  final String url;
  final Widget fallback;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth ? constraints.maxWidth : 640.0;
      final decodeWidth = (width * MediaQuery.devicePixelRatioOf(context))
          .round()
          .clamp(64, 1600);
      return Image.network(
        url,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: decodeWidth,
        fit: fit,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, synchronous) {
          if (synchronous) return child;
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: surface2Of(context)),
              AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: motionTime(context, motionPage),
                curve: motionCurve,
                child: child,
              ),
            ],
          );
        },
        errorBuilder: (_, _, _) => fallback,
      );
    },
  );
}

class VideoUnavailable extends StatelessWidget {
  const VideoUnavailable({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SpotIcon(Glyph.video, color: Colors.white, size: 32, tint: false),
        SizedBox(height: 12),
        Text(
          'Video tidak tersedia',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// Latar berwarna yang dicat terpisah dari konten.
class SpotsBackdrop extends StatelessWidget {
  const SpotsBackdrop({super.key, required this.child, this.market = false});
  final Widget child;
  final bool market;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .72, end: 1),
              duration: motionTime(context, const Duration(milliseconds: 900)),
              curve: motionCurve,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: isDark(context)
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            darkBg,
                            Color(0xFF141D35),
                            Color(0xFF0E1528),
                          ],
                        )
                      : market
                      ? marketGradient
                      : discoveryGradient,
                ),
              ),
              builder: (_, value, child) =>
                  Opacity(opacity: value, child: child),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

class Avatar extends StatelessWidget {
  const Avatar(
    this.name, {
    super.key,
    this.size = 38,
    this.url,
    this.ring = false,
  });
  final String name;
  final double size;

  /// Alamat foto profil. Kosong berarti tampil huruf awal nama.
  final String? url;

  /// Cincin warna-warni seperti profil Spots.
  final bool ring;

  static const _tones = [piko, coral, mint, caramel, grape, tomato];

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? 'S' : name.trim()[0].toUpperCase();
    final tone = _tones[name.hashCode.abs() % _tones.length];
    final radius = BorderRadius.circular(size * .38);
    final source = url;
    final initials = Text(
      letter,
      style: display(size * .46, color: Colors.white, height: 1),
    );
    Widget face = initials;
    if (source != null && source.isNotEmpty) {
      final bytes = memoryImages[source];
      face = ClipRRect(
        borderRadius: radius,
        child: bytes != null
            ? Image.memory(bytes, width: size, height: size, fit: BoxFit.cover)
            : Image.network(
                source,
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                errorBuilder: (_, _, _) => Center(child: initials),
              ),
      );
    }
    final tile = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone,
        borderRadius: radius,
        border: Border.all(color: Colors.white, width: size > 60 ? 3.5 : 2),
        boxShadow: ring
            ? null
            : [
                BoxShadow(
                  color: tone.withValues(alpha: .26),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: face,
    );
    if (!ring) return tile;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .44),
        gradient: const SweepGradient(
          colors: [Color(0xFF5B9BFF), piko, coral, Color(0xFF7CC4FF), Color(0xFF5B9BFF)],
        ),
      ),
      child: tile,
    );
  }
}

/// Tombol bulat dengan latar solid di atas foto atau peta.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.glyph,
    required this.onTap,
    required this.label,
    this.dark = false,
  });
  final Glyph glyph;
  final VoidCallback onTap;
  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: Bouncy(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? darkGlassFill : cardOf(context),
            border: Border.all(
              color: dark ? darkGlassBorder : lineOf(context),
              width: 1.2,
            ),
            boxShadow: surfaceShadow,
          ),
          child: SpotIcon(
            glyph,
            size: 23,
            color: dark ? Colors.white : inkOf(context),
            tint: false,
          ),
        ),
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: color ?? cardOf(context),
      borderRadius: BorderRadius.circular(40),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
      child: child,
    ),
  );
}

/// Kotak pesan singkat untuk galat.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF351A25) : const Color(0xFFFFEEF0),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark ? const Color(0xFF6B2D3F) : const Color(0xFFFFD2D8),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          const Piko(size: 30, mood: PikoMood.wow, bounce: false),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: dark ? const Color(0xFFFFC4CE) : const Color(0xFF8E2C3C),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Coba lagi',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: dark ? const Color(0xFFFF889C) : danger,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keadaan kosong: Piko, satu kalimat, satu tombol.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.action,
    this.onAction,
    this.mood = PikoMood.sleepy,
    this.color = piko,
    this.kind = MascotKind.piko,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final PikoMood mood;
  final Color color;
  final MascotKind kind;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Piko(size: 120, mood: mood, kind: kind, wave: action != null),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: display(24, color: inkOf(context), height: 1.1),
          ),
          if (action != null) ...[
            const SizedBox(height: 22),
            Chunky(onTap: onAction, color: color, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 14),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: title.copyWith(
              fontSize: 22,
              letterSpacing: -.6,
              color: inkOf(context),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

void message(BuildContext context, String value) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));

/// Pemuat adaptif bertahap:
/// - `< 1 dtk`: tampilkan skeleton/lazy placeholder saja (tanpa animasi SpotsLogoLoader)
/// - `1-3 dtk`: tampilkan animasi `SpotsLogoLoader`
/// - `>= 4 dtk`: tambahkan progress bar dan teks pengisi bergantian agar user merasa proses tetap berjalan
class SpotsAdaptiveLoader extends StatefulWidget {
  const SpotsAdaptiveLoader({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
    this.compact = false,
  });

  final bool loading;
  final Widget skeleton;
  final Widget child;
  final bool compact;

  @override
  State<SpotsAdaptiveLoader> createState() => _SpotsAdaptiveLoaderState();
}

class _SpotsAdaptiveLoaderState extends State<SpotsAdaptiveLoader> {
  static const _messages = [
    'Menyiapkan spot di sekitarmu…',
    'Memuat foto dan rute terbaru…',
    'Menyinkronkan rekomendasi tempat…',
    'Hampir siap, merapikan tampilan…',
  ];

  Timer? _stage1;
  Timer? _stage2;
  Timer? _rotate;
  int _phase = 0; // 0: <1s lazy skeleton, 1: 1-3s logo, 2: >=4s logo + filler text
  int _msgIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncTimers();
  }

  @override
  void didUpdateWidget(SpotsAdaptiveLoader old) {
    super.didUpdateWidget(old);
    if (old.loading != widget.loading) {
      _syncTimers();
    }
  }

  void _cancelTimers() {
    _stage1?.cancel();
    _stage2?.cancel();
    _rotate?.cancel();
    _stage1 = null;
    _stage2 = null;
    _rotate = null;
  }

  void _syncTimers() {
    _cancelTimers();
    if (!widget.loading) {
      _phase = 0;
      _msgIndex = 0;
      return;
    }
    _phase = 0;
    _msgIndex = 0;
    _stage1 = Timer(const Duration(seconds: 1), () {
      if (mounted && widget.loading) setState(() => _phase = 1);
    });
    _stage2 = Timer(const Duration(seconds: 4), () {
      if (!mounted || !widget.loading) return;
      setState(() => _phase = 2);
      _rotate = Timer.periodic(const Duration(milliseconds: 2200), (_) {
        if (mounted && widget.loading) {
          setState(() => _msgIndex = (_msgIndex + 1) % _messages.length);
        }
      });
    });
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading) return widget.child;
    if (_phase == 0) return widget.skeleton;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpotsLogoLoader(compact: widget.compact),
            if (_phase >= 2) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    backgroundColor: lineOf(context),
                    color: piko,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: motionTime(context, motionQuick),
                child: Text(
                  _messages[_msgIndex],
                  key: ValueKey(_msgIndex),
                  textAlign: TextAlign.center,
                  style: small.copyWith(fontSize: 12.5, color: mutedOf(context)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Navigasi tipe spot Beranda:
/// mulai dengan seluruh ikon terlihat sekaligus; jika satu ikon ditekan,
/// hanya ikon itu yang melebar menampilkan teks deskripsi sementara yang lain mengecil.
class ExpandableCategoryBar extends StatelessWidget {
  const ExpandableCategoryBar({
    super.key,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final String? selected;
  final ValueChanged<String?> onSelected;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final items = [allCategory, ...spotCategories];
    final hasFocus = selected != null;
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final item in items) ...[
                  _ExpandableTypeChip(
                    item: item,
                    expanded: hasFocus && selected == item.key,
                    shrunk: hasFocus && selected != item.key,
                    onTap: () {
                      if (selected == item.key) {
                        onSelected(null);
                      } else {
                        onSelected(item.key);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandableTypeChip extends StatelessWidget {
  const _ExpandableTypeChip({
    required this.item,
    required this.expanded,
    required this.shrunk,
    required this.onTap,
  });

  final SpotCategory item;
  final bool expanded, shrunk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = expanded ? foregroundOn(item.color) : inkOf(context);
    final size = shrunk ? 38.0 : 44.0;
    final iconSize = shrunk ? 20.0 : 23.0;
    return Semantics(
      selected: expanded,
      button: true,
      label: item.label,
      child: Tooltip(
        message: item.label,
        child: Bouncy(
          onTap: onTap,
          scale: .94,
          child: AnimatedContainer(
            duration: motionTime(context, motionPage),
            curve: easyEaseCurve,
            height: shrunk ? 38 : 44,
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            padding: expanded
                ? const EdgeInsets.symmetric(horizontal: 13)
                : EdgeInsets.zero,
            constraints: BoxConstraints(minWidth: size),
            decoration: BoxDecoration(
              color: expanded ? item.color : cardOf(context),
              borderRadius: BorderRadius.circular(99),
              border: expanded
                  ? Border.all(color: item.color, width: 1.4)
                  : Border.all(
                      color: lineOf(context).withValues(alpha: .45),
                      width: .8,
                    ),
              boxShadow: expanded ? surfaceShadow : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SpotIcon(
                  item.glyph,
                  size: iconSize,
                  color: fg,
                  accent: expanded ? fg : item.color,
                  tint: !expanded,
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: expanded ? 1.0 : 0.0),
                  duration: motionTime(context, motionPage),
                  curve: easyEaseCurve,
                  builder: (_, v, child) => v <= 0.01
                      ? const SizedBox.shrink()
                      : ClipRect(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: v.clamp(0.0, 1.0),
                            child: child,
                          ),
                        ),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 7),
                    child: Text(
                      item.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: fg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Membungkus layar scroll agar bar kontrol atas otomatis tersembunyi saat
/// scroll ke bawah, dan langsung muncul kembali begitu user scroll sedikit ke atas.
class ScrollRevealShell extends StatefulWidget {
  const ScrollRevealShell({
    super.key,
    required this.header,
    required this.child,
    this.revealThreshold = 56,
    this.maxWidth = 1100,
  });

  final Widget header;
  final Widget child;
  final double revealThreshold;
  final double maxWidth;

  @override
  State<ScrollRevealShell> createState() => _ScrollRevealShellState();
}

class _ScrollRevealShellState extends State<ScrollRevealShell>
    with SingleTickerProviderStateMixin {
  double _lastPixels = 0;
  bool _revealed = false;
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _anim = CurvedAnimation(
    parent: _ctrl,
    curve: easyEaseCurve,
    reverseCurve: easyEaseCurve,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _setRevealed(bool show) {
    if (_revealed == show) return;
    _revealed = show;
    if (calm(context)) {
      _ctrl.value = show ? 1.0 : 0.0;
    } else if (show) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
    setState(() {});
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final pixels = notification.metrics.pixels;
    final delta = pixels - _lastPixels;
    _lastPixels = pixels;
    if (pixels <= widget.revealThreshold) {
      _setRevealed(false);
      return false;
    }
    if (delta > 5) {
      _setRevealed(false);
    } else if (delta < -5) {
      _setRevealed(true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final dark = isDark(context);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          top: top + 8,
          left: 12,
          right: 12,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) {
              final visible = _ctrl.value > 0.005;
              return Visibility(
                visible: visible,
                maintainState: true,
                child: IgnorePointer(
                  ignoring: !_revealed,
                  child: ExcludeSemantics(
                    excluding: !_revealed,
                    child: ExcludeFocus(
                      excluding: !_revealed,
                      child: FractionalTranslation(
                        translation: Offset(0, -(1 - _anim.value) * 1.15),
                        child: Opacity(
                          opacity: _anim.value.clamp(0.0, 1.0),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: widget.maxWidth,
                ),
                child: FrostedSurface(
                  radius: 22,
                  sigma: 18,
                  fill: cardOf(context).withValues(alpha: dark ? .64 : .70),
                  borderColor: (dark ? Colors.white : lineOf(context))
                      .withValues(alpha: dark ? .14 : .85),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .32 : .10),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                  child: widget.header,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Wadah ikon konsentris: sudut dalam selalu `outerRadius - padding`
/// agar lengkungan ikon dan pembungkusnya sejalan secara optik.
class ConcentricIcon extends StatelessWidget {
  const ConcentricIcon({
    super.key,
    required this.glyph,
    required this.tone,
    this.size = 40,
    this.iconSize = 18,
    this.outerRadius = radiusControl,
    this.padding = 4,
    this.fillAlpha = .14,
    this.foreground,
    this.filled = false,
  });

  final Glyph glyph;
  final Color tone;
  final double size;
  final double iconSize;
  final double outerRadius;
  final double padding;
  final double fillAlpha;
  final Color? foreground;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final radius = innerRadius(outerRadius, padding);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? tone : tone.withValues(alpha: fillAlpha),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: SpotIcon(
        glyph,
        size: iconSize,
        color: foreground ?? (filled ? Colors.white : tone),
        tint: false,
      ),
    );
  }
}

class SpotsSegment<T> {
  const SpotsSegment({required this.value, required this.label, this.glyph});
  final T value;
  final String label;
  final Glyph? glyph;
}

/// Kontrol bersegmen tunggal dengan indikator geser untuk mengganti mode/filter
/// tanpa memecah tampilan menjadi deretan banyak pill.
class SpotsSegmentedControl<T> extends StatelessWidget {
  const SpotsSegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.compact = false,
    this.accent = coral,
  });

  final List<SpotsSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final bool compact;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    assert(segments.isNotEmpty);
    final selectedIndex = segments
        .indexWhere((s) => s.value == value)
        .clamp(0, segments.length - 1);
    final outer = compact ? radiusControl : 16.0;
    const pad = 4.0;
    final thumbRadius = innerRadius(outer, pad);
    final height = compact ? 38.0 : 44.0;

    return Container(
      height: height,
      padding: const EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: surface2Of(context),
        borderRadius: BorderRadius.circular(outer),
        border: Border.all(color: lineOf(context)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = segments.length;
          final slotWidth = constraints.maxWidth / count;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: motionTime(context, motionPage),
                curve: motionCurve,
                left: slotWidth * selectedIndex,
                top: 0,
                bottom: 0,
                width: slotWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cardOf(context),
                    borderRadius: BorderRadius.circular(thumbRadius),
                    border: Border.all(
                      color: isDark(context)
                          ? Colors.white.withValues(alpha: .08)
                          : lineOf(context),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark(context) ? .28 : .06,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final seg in segments)
                    Expanded(
                      child: Bouncy(
                        scale: .97,
                        onTap: () {
                          if (seg.value != value) {
                            HapticFeedback.selectionClick();
                            onChanged(seg.value);
                          }
                        },
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (seg.glyph != null) ...[
                                  SpotIcon(
                                    seg.glyph!,
                                    size: compact ? 14 : 15,
                                    color: seg.value == value
                                        ? accent
                                        : mutedOf(context),
                                    tint: false,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: Text(
                                    seg.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: small.copyWith(
                                      fontSize: compact ? 12.2 : 13.0,
                                      fontWeight: seg.value == value
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: seg.value == value
                                          ? inkOf(context)
                                          : mutedOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class SpotsOverflowItem<T> {
  const SpotsOverflowItem({
    required this.value,
    required this.label,
    required this.glyph,
    this.destructive = false,
  });

  final T value;
  final String label;
  final Glyph glyph;
  final bool destructive;
}

/// Tombol menu luapan (`...`) untuk aksi sekunder/jarang dipakai.
class SpotsOverflowMenu<T> extends StatelessWidget {
  const SpotsOverflowMenu({
    super.key,
    required this.items,
    required this.onSelected,
    this.tooltip = 'Opsi lainnya',
    this.size = 40,
  });

  final List<SpotsOverflowItem<T>> items;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: tooltip,
    onSelected: (v) {
      HapticFeedback.selectionClick();
      onSelected(v);
    },
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radiusControl + 2),
      side: BorderSide(color: lineOf(context)),
    ),
    color: cardOf(context),
    itemBuilder: (context) => [
      for (final item in items)
        PopupMenuItem<T>(
          value: item.value,
          child: Row(
            children: [
              SpotIcon(
                item.glyph,
                size: 16,
                color: item.destructive ? danger : inkOf(context),
                tint: false,
              ),
              const SizedBox(width: 10),
              Text(
                item.label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: item.destructive ? danger : inkOf(context),
                ),
              ),
            ],
          ),
        ),
    ],
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: surface2Of(context),
        borderRadius: BorderRadius.circular(radiusControl),
        border: Border.all(color: lineOf(context)),
      ),
      alignment: Alignment.center,
      child: SpotIcon(
        Glyph.more,
        size: 18,
        color: inkOf(context),
        tint: false,
      ),
    ),
  );
}
