import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'game.dart';
import 'profile_page.dart';
import 'share.dart';
import 'route_page.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'ui/motion.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

/// Feed vertikal layar penuh. Geser ke atas untuk spot berikutnya.
class ReelsView extends StatefulWidget {
  const ReelsView({
    super.key,
    required this.spots,
    required this.repo,
    required this.onChanged,
    required this.onOpenStore,
    this.initialIndex = 0,
    this.loading = false,
    this.bottomInset = 0,
    this.refreshTick = 0,
  });

  final List<Spot> spots;
  final SpotsRepository repo;
  final VoidCallback onChanged;
  final ValueChanged<String> onOpenStore;
  final int initialIndex;
  final bool loading;
  final double bottomInset;
  final int refreshTick;

  @override
  State<ReelsView> createState() => _ReelsViewState();
}

class _ReelsViewState extends State<ReelsView> {
  late final controller = PageController(initialPage: widget.initialIndex);
  late int current = widget.initialIndex;
  bool hint = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => hint = false);
    });
    GameState.instance.track('reel');
  }

  @override
  void didUpdateWidget(covariant ReelsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      if (controller.hasClients && current != 0) {
        if (calm(context)) {
          controller.jumpToPage(0);
        } else {
          controller.animateToPage(
            0,
            duration: motionPage,
            curve: easyEaseCurve,
          );
        }
      }
      widget.onChanged();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading && widget.spots.isEmpty) {
      return const ColoredBox(
        color: Color(0xFF070B19),
        child: SpotsAdaptiveLoader(
          loading: true,
          skeleton: Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
          child: SizedBox.shrink(),
        ),
      );
    }
    if (widget.spots.isEmpty) {
      return const ColoredBox(
        color: ink,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpotIcon(Glyph.play, size: 52, color: Colors.white, tint: false),
              SizedBox(height: 12),
              Text(
                'Belum ada reels.',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ColoredBox(
      color: const Color(0xFF070B19),
      child: LayoutBuilder(
        builder: (context, box) {
          final theater = box.maxWidth >= 560 && box.maxHeight >= 500;
          final stageWidth = theater
              ? math.min(460.0, box.maxHeight * .64).clamp(360.0, 480.0)
              : box.maxWidth;
          final headerTop = theater
              ? 14.0
              : MediaQuery.paddingOf(context).top + 8.0;
          Widget stage = Stack(
            children: [
              PageView.builder(
                controller: controller,
                scrollDirection: Axis.vertical,
                itemCount: widget.spots.length,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    current = i;
                    hint = false;
                  });
                  GameState.instance.track('reel');
                },
                itemBuilder: (context, i) => ReelPage(
                  key: ValueKey(widget.spots[i].id),
                  spot: widget.spots[i],
                  repo: widget.repo,
                  active: i == current,
                  onChanged: widget.onChanged,
                  onOpenStore: widget.onOpenStore,
                  bottomInset: widget.bottomInset,
                  topInset: headerTop,
                ),
              ),
              IgnorePointer(
                child: AnimatedSwitcher(
                  duration: motionTime(context, motionPage),
                  child: hint
                      ? const Align(
                          key: ValueKey('petunjuk'),
                          alignment: Alignment(0, .25),
                          child: _SwipeHint(),
                        )
                      : const SizedBox.expand(key: ValueKey('selesai')),
                ),
              ),
              if (widget.spots.isNotEmpty &&
                  current == widget.spots.length - 1)
                Positioned(
                  top: headerTop + 4,
                  left: 16,
                  right: 16,
                  child: Center(
                    child: Bouncy(
                      onTap: () {
                        if (!controller.hasClients) return;
                        if (calm(context)) {
                          controller.jumpToPage(0);
                        } else {
                          controller.animateToPage(
                            0,
                            duration: motionPage,
                            curve: easyEaseCurve,
                          );
                        }
                      },
                      child: FrostedSurface(
                        dark: true,
                        radius: 99,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SpotIcon(
                              Glyph.check,
                              size: 14,
                              color: mint,
                              accent: sky,
                              tint: false,
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Sudah di reels paling akhir',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            if (widget.spots.length > 1) ...[
                              const SizedBox(width: 8),
                              Text(
                                'Ulang',
                                style: TextStyle(
                                  color: sky,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
          if (!theater) return stage;
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Container(
                width: stageWidth,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .14),
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 36,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(27),
                  child: stage,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SwipeHint extends StatefulWidget {
  const _SwipeHint();
  @override
  State<_SwipeHint> createState() => _SwipeHintState();
}

class _SwipeHintState extends State<_SwipeHint>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: controller,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, calm(context) ? 0 : 10 - controller.value * 20),
            child: child,
          ),
          child: Transform.rotate(
            angle: 1.5708,
            child: const SpotIcon(
              Glyph.back,
              size: 34,
              color: Colors.white,
              tint: false,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Geser ke atas',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
        ),
      ],
    ),
  );
}

class ReelPage extends StatefulWidget {
  const ReelPage({
    super.key,
    required this.spot,
    required this.repo,
    required this.active,
    required this.onChanged,
    required this.onOpenStore,
    this.bottomInset = 0,
    this.topInset,
  });
  final Spot spot;
  final SpotsRepository repo;
  final bool active;
  final VoidCallback onChanged;
  final ValueChanged<String> onOpenStore;
  final double bottomInset;
  final double? topInset;

  @override
  State<ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<ReelPage> with TickerProviderStateMixin {
  static const slide = Duration(milliseconds: 5200);
  late final reactions = Reactions(widget.spot);
  late final progress = AnimationController(vsync: this, duration: slide);
  late final heart = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  int index = 0;
  bool paused = false, expanded = false;

  int get count => widget.spot.media.isEmpty ? 1 : widget.spot.media.length;

  @override
  void initState() {
    super.initState();
    progress.addStatusListener((status) {
      if (status == AnimationStatus.completed) next(loop: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context) || !widget.active || paused) {
      progress.stop();
    } else {
      progress.forward();
    }
  }

  @override
  void didUpdateWidget(ReelPage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !calm(context)) {
      progress.forward(from: 0);
    } else if (!widget.active && old.active) {
      progress.stop();
      setState(() => index = 0);
    }
  }

  @override
  void dispose() {
    progress.dispose();
    heart.dispose();
    super.dispose();
  }

  void next({bool loop = false}) {
    setState(() => index = index + 1 < count ? index + 1 : (loop ? 0 : index));
    progress.reset();
    if (!calm(context)) progress.forward();
  }

  void previous() {
    setState(() => index = index > 0 ? index - 1 : 0);
    progress.reset();
    if (!calm(context)) progress.forward();
  }

  Future<void> like({bool fromDoubleTap = false}) async {
    if (fromDoubleTap) {
      if (!calm(context)) heart.forward(from: 0);
      HapticFeedback.mediumImpact();
    }
    final was = reactions.liked;
    final ok = await reactions.toggle(
      context,
      widget.repo,
      widget.spot.id,
      'like',
      value: fromDoubleTap ? true : null,
    );
    if (ok && !was && reactions.liked) GameState.instance.track('like');
  }

  Future<void> save() async {
    final was = reactions.saved;
    final ok = await reactions.toggle(
      context,
      widget.repo,
      widget.spot.id,
      'save',
    );
    if (ok && !was) GameState.instance.track('save');
    if (ok) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot;
    final media = spot.media.isEmpty
        ? null
        : spot.media[index.clamp(0, spot.media.length - 1)];
    final bottom = widget.bottomInset + 18;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: () => like(fromDoubleTap: true),
      onLongPressStart: (_) {
        setState(() => paused = true);
        progress.stop();
      },
      onLongPressEnd: (_) {
        setState(() => paused = false);
        if (!calm(context)) progress.forward();
      },
      onTapUp: (details) {
        final width = context.size?.width ?? 1;
        details.localPosition.dx < width * .3 ? previous() : next();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: motionTime(context, motionPage),
            child: KeyedSubtree(
              key: ValueKey('${spot.id}-$index'),
              child: media == null || media.path.startsWith('demo:')
                  ? _ReelStillFrame(
                      backdrop: DemoCover(
                        seed: media?.path ?? 'demo:${spot.category}:${spot.id}',
                      ),
                      foreground: DemoCover(
                        seed: media?.path ?? 'demo:${spot.category}:${spot.id}',
                        fit: BoxFit.contain,
                      ),
                    )
                  : media.type == 'video'
                  ? _ReelVideo(
                      url: widget.repo.publicMediaUrl(media.path),
                      playing: widget.active && !paused,
                    )
                  : _ReelStillFrame(
                      backdrop: SpotImage(
                        url: widget.repo.publicMediaUrl(media.path),
                        fallback: DemoCover(
                          seed: 'demo:${spot.category}:${spot.id}',
                        ),
                      ),
                      foreground: SpotImage(
                        url: widget.repo.publicMediaUrl(media.path),
                        fit: BoxFit.contain,
                        fallback: DemoCover(
                          seed: 'demo:${spot.category}:${spot.id}',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .18, .55, 1],
                  colors: [
                    Color(0x88000000),
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xCC0B1233),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: widget.bottomInset + 4,
            child: Row(
              children: [
                for (var i = 0; i < count; i++)
                  Expanded(
                    child: Container(
                      height: 2.5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .28),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      alignment: Alignment.centerLeft,
                      child: i < index
                          ? Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            )
                          : i == index
                          ? AnimatedBuilder(
                              animation: progress,
                              builder: (_, _) => FractionallySizedBox(
                                widthFactor: progress.value,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: heart,
                builder: (_, _) {
                  final t = heart.value;
                  if (t == 0 || t == 1) return const SizedBox.shrink();
                  final grow = Curves.elasticOut.transform(
                    (t * 1.6).clamp(0, 1),
                  );
                  return Opacity(
                    opacity: t < .7 ? 1 : 1 - (t - .7) / .3,
                    child: CustomPaint(
                      painter: BurstPainter(t, const [
                        coral,
                        yellow,
                        Colors.white,
                      ], count: 14),
                      child: Center(
                        child: Transform.rotate(
                          angle: -.15,
                          child: Transform.scale(
                            scale: grow,
                            child: const SpotIcon(
                              Glyph.heart,
                              size: 130,
                              color: Colors.white,
                              accent: coral,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          if (paused)
            const Center(
              child: IgnorePointer(
                child: SpotIcon(
                  Glyph.play,
                  size: 72,
                  color: Colors.white,
                  accent: Color(0x55000000),
                ),
              ),
            ),
          Positioned(
            right: 8,
            bottom: widget.bottomInset + 14,
            child: ListenableBuilder(
              listenable: reactions,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RailButton(
                    label: spot.author,
                    child: Tooltip(
                      message: spot.author,
                      child: GestureDetector(
                        onTap: () =>
                            openProfile(context, widget.repo, spot.ownerId),
                        child: Avatar(
                          spot.author,
                          size: 36,
                          url: widget.repo.avatarUrl(spot.authorAvatar),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _RailToggle(
                    glyph: Glyph.heart,
                    active: reactions.liked,
                    color: coral,
                    count: compact(reactions.likes),
                    label: 'Suka',
                    onTap: like,
                  ),
                  _RailToggle(
                    glyph: Glyph.chat,
                    active: false,
                    color: piko,
                    count: compact(spot.comments),
                    label: 'Komentar',
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: false,
                      backgroundColor: Colors.transparent,
                      builder: (_) => _ReelCommentsSheet(
                        spot: spot,
                        repo: widget.repo,
                        onChanged: widget.onChanged,
                      ),
                    ),
                  ),
                  _RailToggle(
                    glyph: Glyph.bookmark,
                    active: reactions.saved,
                    color: yellow,
                    label: 'Simpan',
                    onTap: save,
                  ),
                  _RailToggle(
                    glyph: Glyph.share,
                    active: false,
                    color: mint,
                    label: 'Bagikan',
                    onTap: () => shareSpot(context, widget.repo, spot),
                  ),
                  _RailToggle(
                    glyph: Glyph.route,
                    active: false,
                    color: sky,
                    label: 'Buka rute',
                    onTap: () => openRoute(context, spot),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 68,
            bottom: bottom,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (spot.storeId != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ShopPill(
                      onTap: () => widget.onOpenStore(spot.storeId!),
                    ),
                  ),
                Text(
                  spot.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: display(28, color: Colors.white, height: 1.05),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    spot.author,
                    spot.city,
                    if (spot.distanceKm != null)
                      distanceLabel(spot.distanceKm!),
                  ].join(' · '),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => setState(() => expanded = !expanded),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    alignment: Alignment.topLeft,
                    child: Text(
                      spot.story,
                      maxLines: expanded ? 8 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .88),
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopPill extends StatefulWidget {
  const _ShopPill({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_ShopPill> createState() => _ShopPillState();
}

class _ShopPillState extends State<_ShopPill>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) controller.value = 1;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Bouncy(
    onTap: widget.onTap,
    child: AnimatedBuilder(
      animation: controller,
      builder: (_, child) {
        final t = controller.value;
        final wiggle = t < .2 ? (t < .1 ? t : .2 - t) * 1.2 : 0.0;
        return Transform.rotate(angle: wiggle, child: child);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 7, 14, 7),
        decoration: BoxDecoration(
          color: yellow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ink, width: 2),
          boxShadow: const [BoxShadow(color: ink, offset: Offset(0, 3))],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpotIcon(Glyph.bag, size: 20, accent: Colors.white),
            SizedBox(width: 6),
            Text(
              'Belanja di sini',
              style: TextStyle(fontWeight: FontWeight.w900, color: ink),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RailButton extends StatelessWidget {
  const _RailButton({required this.child, required this.label});
  final Widget child;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(label: label, child: child);
}

class _RailToggle extends StatelessWidget {
  const _RailToggle({
    required this.glyph,
    required this.active,
    required this.color,
    this.count,
    required this.label,
    required this.onTap,
  });
  final Glyph glyph;
  final bool active;
  final Color color;
  final String? count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Tooltip(
      message: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopToggle(
            active: active,
            label: label,
            size: 36,
            colors: [color, yellow, Colors.white],
            onTap: onTap,
            builder: (on) => SpotIcon(
              glyph,
              size: 22,
              color: Colors.white,
              accent: on ? color : Colors.black.withValues(alpha: .38),
            ),
          ),
          if (count != null)
            Text(
              count!,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 10.5,
                height: 1.05,
                shadows: [Shadow(color: Color(0x88000000), blurRadius: 5)],
              ),
            ),
        ],
      ),
    ),
  );
}

class _ReelCommentsSheet extends StatefulWidget {
  const _ReelCommentsSheet({
    required this.spot,
    required this.repo,
    required this.onChanged,
  });
  final Spot spot;
  final SpotsRepository repo;
  final VoidCallback onChanged;

  @override
  State<_ReelCommentsSheet> createState() => _ReelCommentsSheetState();
}

class _ReelCommentsSheetState extends State<_ReelCommentsSheet> {
  final controller = TextEditingController();
  final focusNode = FocusNode();
  late Future<List<SpotComment>> comments = widget.repo.comments(widget.spot.id);
  SpotComment? replyingTo;
  bool sending = false;

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (controller.text.trim().isEmpty) return;
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      return;
    }
    setState(() => sending = true);
    final target = replyingTo;
    try {
      await widget.repo.addComment(
        widget.spot.id,
        controller.text,
        parentId: target?.id,
        replyToUsername: target == null
            ? null
            : (target.username.isNotEmpty ? target.username : target.author),
      );
      GameState.instance.track('comment');
      controller.clear();
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        replyingTo = null;
        comments = widget.repo.comments(widget.spot.id);
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> removeComment(SpotComment c) async {
    try {
      await widget.repo.deleteComment(c.id);
      setState(() => comments = widget.repo.comments(widget.spot.id));
      widget.onChanged();
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .72,
        ),
        decoration: const BoxDecoration(
          color: darkGlassFill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: darkGlassBorder, width: 1.2)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Komentar',
                        style: display(22, color: Colors.white),
                      ),
                    ),
                    Bouncy(
                      onTap: () {
                        Navigator.pop(context);
                        openSpot(
                          context,
                          widget.spot,
                          widget.repo,
                          widget.onChanged,
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          'Detail spot',
                          style: TextStyle(
                            color: sky,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: darkGlassBorder),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: CommentsThread(
                    future: comments,
                    repo: widget.repo,
                    dark: true,
                    onReply: (c) {
                      setState(() => replyingTo = c);
                      focusNode.requestFocus();
                    },
                    onDelete: removeComment,
                    onBlocked: () {
                      setState(
                        () => comments = widget.repo.comments(widget.spot.id),
                      );
                      widget.onChanged();
                    },
                  ),
                ),
              ),
              CommentComposerBar(
                controller: controller,
                focusNode: focusNode,
                sending: sending,
                replyingTo: replyingTo,
                dark: true,
                onCancelReply: () => setState(() => replyingTo = null),
                onSend: send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bingkai foto Reels tanpa zoom-in: foto utuh (contain) di atas latar buram gelap.
class _ReelStillFrame extends StatelessWidget {
  const _ReelStillFrame({required this.backdrop, required this.foreground});
  final Widget backdrop, foreground;

  @override
  Widget build(BuildContext context) {
    final reduced = calm(context);
    return ColoredBox(
      color: const Color(0xFF070B19),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!reduced)
            Opacity(
              opacity: .38,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: backdrop,
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(color: Color(0x52050918)),
          ),
          foreground,
        ],
      ),
    );
  }
}

class _ReelVideo extends StatefulWidget {
  const _ReelVideo({required this.url, required this.playing});
  final String url;
  final bool playing;
  @override
  State<_ReelVideo> createState() => _ReelVideoState();
}

class _ReelVideoState extends State<_ReelVideo> {
  late final VideoPlayerController controller;
  late final AppLifecycleListener lifecycle;
  bool ready = false, failed = false, visible = true, foreground = true;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        foreground = state == AppLifecycleState.resumed;
        syncPlayback();
      },
    );
    controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    unawaited(
      controller
          .initialize()
          .then((_) async {
            await controller.setLooping(true);
            await controller.setVolume(0);
            if (!mounted) return;
            setState(() => ready = true);
            syncPlayback();
          })
          .catchError((Object _) {
            if (mounted) setState(() => failed = true);
          }),
    );
  }

  @override
  void didUpdateWidget(_ReelVideo old) {
    super.didUpdateWidget(old);
    syncPlayback();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.valuesOf(context).enabled;
    syncPlayback();
  }

  void syncPlayback() {
    if (!ready) return;
    widget.playing && visible && foreground
        ? controller.play()
        : controller.pause();
  }

  @override
  void dispose() {
    lifecycle.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: failed
        ? const VideoUnavailable()
        : ready
        ? FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          )
        : const Center(child: CircularProgressIndicator(color: Colors.white)),
  );
}
