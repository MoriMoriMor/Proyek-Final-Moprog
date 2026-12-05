import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import 'game.dart';
import 'profile_page.dart';
import 'share.dart';
import 'welcome.dart';
import 'market.dart';
import 'market_screens.dart';
import 'route_page.dart';
import 'place_page.dart';
import 'spot.dart';
import 'spots_repository.dart';
import 'ui/motion.dart';
import 'ui/piko.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

String friendlyError(Object error) {
  if (error is PostgrestException) {
    final msg = error.message.toLowerCase();
    if (error.code == '23505' ||
        msg.contains('username sudah dipakai') ||
        msg.contains('profiles_username')) {
      return 'Username sudah dipakai pengguna lain.';
    }
    if (msg.contains('email ini sudah terdaftar')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    return error.message;
  }
  if (error is AuthException) {
    final text = error.message.toLowerCase();
    if (text.contains('invalid login')) return 'Email atau kata sandi salah.';
    if (text.contains('already registered') ||
        text.contains('user already exists') ||
        text.contains('email ini sudah terdaftar')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (text.contains('username sudah dipakai') ||
        text.contains('profiles_username')) {
      return 'Username sudah dipakai pengguna lain.';
    }
    return error.message;
  }
  if (error is PlatformException) {
    if (error.code == 'camera_access_denied') {
      return 'Izin kamera ditolak. Aktifkan di pengaturan perangkat.';
    }
    if (error.code == 'photo_access_denied') {
      return 'Izin galeri ditolak. Aktifkan di pengaturan perangkat.';
    }
  }
  final text = error.toString();
  if (text.contains('SocketException') || text.contains('ClientException')) {
    return 'Koneksi putus. Cek internetmu.';
  }
  return text.replaceFirst('Bad state: ', '');
}

String distanceLabel(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : km < 100
    ? '${km.toStringAsFixed(1)} km'
    : '${km.round()} km';

String compact(int value) => value >= 1000
    ? '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}rb'
    : '$value';

/// Status suka dan simpan yang langsung berubah di layar,
/// lalu dikembalikan jika permintaan ke server gagal.
class Reactions extends ChangeNotifier {
  Reactions(Spot spot)
    : liked = spot.liked,
      saved = spot.saved,
      likes = spot.likes;

  bool liked, saved;
  int likes;

  Future<bool> toggle(
    BuildContext context,
    SpotsRepository repo,
    String postId,
    String kind, {
    bool? value,
  }) async {
    if (repo.userId == null) {
      await openAuth(context, repo);
      return false;
    }
    final on = value ?? !(kind == 'like' ? liked : saved);
    final before = (liked, saved, likes);
    if (kind == 'like') {
      if (liked == on) return true;
      liked = on;
      likes += on ? 1 : -1;
    } else {
      saved = on;
    }
    notifyListeners();
    try {
      await repo.setReaction(postId, kind, on);
      return true;
    } catch (e) {
      liked = before.$1;
      saved = before.$2;
      likes = before.$3;
      notifyListeners();
      if (context.mounted) message(context, friendlyError(e));
      return false;
    }
  }
}

class SpotCard extends StatefulWidget {
  const SpotCard({
    super.key,
    required this.spot,
    required this.repo,
    required this.onChanged,
    required this.onOpen,
    this.onReactionChanged,
  });
  final Spot spot;
  final SpotsRepository repo;
  final VoidCallback onChanged, onOpen;
  final ValueChanged<Spot>? onReactionChanged;

  @override
  State<SpotCard> createState() => _SpotCardState();
}

class _SpotCardState extends State<SpotCard>
    with SingleTickerProviderStateMixin {
  late Reactions reactions = Reactions(widget.spot);
  late final heart = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(SpotCard old) {
    super.didUpdateWidget(old);
    if (old.spot != widget.spot) reactions = Reactions(widget.spot);
  }

  @override
  void dispose() {
    heart.dispose();
    super.dispose();
  }

  Future<void> doubleTapLike() async {
    if (!calm(context)) heart.forward(from: 0);
    HapticFeedback.mediumImpact();
    final was = reactions.liked;
    final ok = await reactions.toggle(
      context,
      widget.repo,
      widget.spot.id,
      'like',
      value: true,
    );
    if (ok && !was) GameState.instance.track('like');
    if (ok) rememberReactions();
  }

  Future<void> toggle(String kind) async {
    final was = kind == 'like' ? reactions.liked : reactions.saved;
    final ok = await reactions.toggle(
      context,
      widget.repo,
      widget.spot.id,
      kind,
    );
    if (ok && !was) GameState.instance.track(kind);
    if (ok) rememberReactions();
    if (ok && kind == 'save') widget.onChanged();
  }

  void rememberReactions() {
    widget.onReactionChanged?.call(
      widget.spot.copyWith(
        liked: reactions.liked,
        saved: reactions.saved,
        likes: reactions.likes,
        saves:
            widget.spot.saves +
            (reactions.saved == widget.spot.saved
                ? 0
                : reactions.saved
                ? 1
                : -1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot;
    final category = categoryOf(spot.category);
    return Bouncy(
      scale: .985,
      onTap: widget.onOpen,
      onDoubleTap: doubleTapLike,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cardOf(context),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: lineOf(context), width: 1.4),
          boxShadow: surfaceShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(25),
              child: Stack(
                children: [
                  Hero(
                    tag: 'media-${spot.id}',
                    child: SpotGallery(
                      media: spot.media,
                      repo: widget.repo,
                      height: ((MediaQuery.sizeOf(context).width - 48) * .92)
                          .clamp(248.0, 360.0),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 14,
                    child: CategorySticker(category),
                  ),
                  if (spot.distanceKm != null)
                    Positioned(
                      right: 12,
                      top: 12,
                      child: FrostedSurface(
                        radius: 99,
                        sigma: 14,
                        fill: glassStrong,
                        padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SpotIcon(
                              Glyph.pin,
                              size: 14,
                              color: blue,
                              tint: false,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              distanceLabel(spot.distanceKm!),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(child: _BigHeart(controller: heart)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spot.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: title.copyWith(color: inkOf(context)),
                  ),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () =>
                        openProfile(context, widget.repo, spot.ownerId),
                    child: Row(
                      children: [
                        Avatar(
                          spot.author,
                          size: 22,
                          url: widget.repo.avatarUrl(spot.authorAvatar),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            '${spot.author} · ${spot.city}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: small.copyWith(color: mutedOf(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (spot.story.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      spot.story,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark(context)
                            ? Colors.white70
                            : const Color(0xFF3B4670),
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ListenableBuilder(
              listenable: reactions,
              builder: (context, _) => Row(
                children: [
                  PopToggle(
                    active: reactions.liked,
                    label: reactions.liked ? 'Batal suka' : 'Suka',
                    onTap: () => toggle('like'),
                    builder: (on) => SpotIcon(
                      Glyph.heart,
                      size: 26,
                      color: on ? edgeOf(coral) : inkOf(context),
                      accent: on ? coral : const Color(0xFFFFD6DD),
                    ),
                  ),
                  _Count(reactions.likes),
                  const SizedBox(width: 6),
                  Bouncy(
                    onTap: widget.onOpen,
                    child: Semantics(
                      button: true,
                      label: 'Komentar',
                      child: SizedBox.square(
                        dimension: 44,
                        child: Center(
                          child: SpotIcon(
                            Glyph.chat,
                            size: 25,
                            color: inkOf(context),
                            accent: const Color(0xFFCFD9FF),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _Count(spot.comments),
                  const SizedBox(width: 6),
                  Bouncy(
                    onTap: () => shareSpot(context, widget.repo, spot),
                    child: Semantics(
                      button: true,
                      label: 'Bagikan',
                      child: SizedBox.square(
                        dimension: 44,
                        child: Center(
                          child: SpotIcon(
                            Glyph.share,
                            size: 25,
                            color: inkOf(context),
                            accent: const Color(0xFFC6F1E2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  PopToggle(
                    active: reactions.saved,
                    label: reactions.saved ? 'Hapus dari simpanan' : 'Simpan',
                    colors: const [yellow, caramel, piko],
                    onTap: () => toggle('save'),
                    builder: (on) => SpotIcon(
                      Glyph.bookmark,
                      size: 26,
                      color: on ? edgeOf(caramel) : inkOf(context),
                      accent: on ? yellow : const Color(0xFFFFEBC2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value);
  final int value;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 260),
    transitionBuilder: (child, animation) => SlideTransition(
      position: Tween(
        begin: const Offset(0, .6),
        end: Offset.zero,
      ).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: Text(
      compact(value),
      key: ValueKey(value),
      style: TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: 14,
        color: inkOf(context),
      ),
    ),
  );
}

class _BigHeart extends StatelessWidget {
  const _BigHeart({required this.controller});
  final AnimationController controller;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final t = controller.value;
      if (t == 0 || t == 1) return const SizedBox.shrink();
      final grow = Curves.elasticOut.transform((t * 1.6).clamp(0, 1));
      final fade = t < .7 ? 1.0 : 1 - (t - .7) / .3;
      return Opacity(
        opacity: fade,
        child: CustomPaint(
          painter: BurstPainter(t, const [
            coral,
            yellow,
            Colors.white,
          ], count: 12),
          child: Center(
            child: Transform.rotate(
              angle: -.12,
              child: Transform.scale(
                scale: grow,
                child: SpotIcon(
                  Glyph.heart,
                  size: 110,
                  color: Colors.white,
                  accent: coral,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class SpotGallery extends StatefulWidget {
  const SpotGallery({
    super.key,
    required this.media,
    required this.repo,
    this.height = 320,
  });
  final List<SpotMedia> media;
  final SpotsRepository repo;
  final double height;
  @override
  State<SpotGallery> createState() => _SpotGalleryState();
}

class _SpotGalleryState extends State<SpotGallery> {
  int current = 0;
  @override
  Widget build(BuildContext context) {
    if (widget.media.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const DemoCover(seed: 'kosong:destinasi'),
      );
    }
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          PageView.builder(
            itemCount: widget.media.length,
            onPageChanged: (value) => setState(() => current = value),
            itemBuilder: (context, index) {
              final item = widget.media[index];
              if (item.path.startsWith('demo:')) {
                return DemoCover(seed: item.path);
              }
              final url = widget.repo.publicMediaUrl(item.path);
              return item.type == 'video'
                  ? SpotVideo(
                      key: ValueKey(item.path),
                      url: url,
                      active: current == index,
                    )
                  : SpotImage(
                      url: url,
                      fallback: const ColoredBox(
                        color: pale,
                        child: Center(child: SpotIcon(Glyph.gallery, size: 36)),
                      ),
                    );
            },
          ),
          if (widget.media.length > 1)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  widget.media.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    width: current == i ? 20 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: current == i
                          ? Colors.white
                          : Colors.white.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sampul foto kategori untuk data demo dan cadangan media.
class DemoCover extends StatelessWidget {
  const DemoCover({super.key, required this.seed, this.fit = BoxFit.cover});
  final String seed;
  final BoxFit fit;

  static String _assetFor(String categoryKey, int hash) =>
      switch (categoryKey) {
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

  @override
  Widget build(BuildContext context) {
    final parts = seed.split(':');
    final key = parts.length > 1 ? parts[1] : 'destinasi';
    final hash = seed.hashCode.abs();
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _assetFor(key, hash),
          fit: fit,
          gaplessPlayback: true,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0x18192553),
                Colors.transparent,
                ink.withValues(alpha: .18),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SpotVideo extends StatefulWidget {
  const SpotVideo({super.key, required this.url, required this.active});
  final String url;
  final bool active;
  @override
  State<SpotVideo> createState() => _SpotVideoState();
}

class _SpotVideoState extends State<SpotVideo> {
  late final VideoPlayerController controller;
  late final AppLifecycleListener lifecycle;
  bool ready = false, failed = false;
  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onInactive: () => controller.pause());
    controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize()
          .then((_) {
            if (mounted) setState(() => ready = true);
          })
          .catchError((Object _) {
            if (mounted) setState(() => failed = true);
          });
    controller.setLooping(true);
    controller.setVolume(0);
  }

  @override
  void didUpdateWidget(covariant SpotVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) controller.pause();
  }

  @override
  void dispose() {
    lifecycle.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    color: ink,
    child: failed
        ? const VideoUnavailable()
        : ready
        ? Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
              Center(
                child: GlassButton(
                  dark: true,
                  label: controller.value.isPlaying
                      ? 'Jeda video'
                      : 'Putar video',
                  glyph: controller.value.isPlaying ? Glyph.close : Glyph.play,
                  onTap: () => setState(
                    () => controller.value.isPlaying
                        ? controller.pause()
                        : controller.play(),
                  ),
                ),
              ),
            ],
          )
        : const Center(child: CircularProgressIndicator(color: Colors.white)),
  );
}

Future<void> openSpot(
  BuildContext context,
  Spot spot,
  SpotsRepository repo,
  VoidCallback onChanged,
) => Navigator.push(
  context,
  PageRouteBuilder<void>(
    transitionDuration: motionTime(context, motionReveal),
    reverseTransitionDuration: motionTime(context, motionPage),
    pageBuilder: (_, _, _) =>
        SpotDetail(spot: spot, repo: repo, onChanged: onChanged),
    transitionsBuilder: (context, animation, _, child) {
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curve,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .06),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
      );
    },
  ),
);

class SpotDetail extends StatefulWidget {
  const SpotDetail({
    super.key,
    required this.spot,
    required this.repo,
    required this.onChanged,
  });
  final Spot spot;
  final SpotsRepository repo;
  final VoidCallback onChanged;
  @override
  State<SpotDetail> createState() => _SpotDetailState();
}

class _SpotDetailState extends State<SpotDetail> {
  final comment = TextEditingController();
  final commentFocus = FocusNode();
  late Future<List<SpotComment>> comments = widget.repo.comments(
    widget.spot.id,
  );
  late final reactions = Reactions(widget.spot);
  late Spot spot = widget.spot;
  late Future<List<Spot>> place = widget.spot.placeId == null
      ? Future.value(const <Spot>[])
      : widget.repo.placeSpots(widget.spot.placeId!);
  int commentCount = 0;
  bool sending = false;
  SpotComment? replyingTo;

  @override
  void initState() {
    super.initState();
    commentCount = widget.spot.comments;
  }

  @override
  void dispose() {
    comment.dispose();
    commentFocus.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (comment.text.trim().isEmpty) return;
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      return;
    }
    setState(() => sending = true);
    final target = replyingTo;
    try {
      await widget.repo.addComment(
        widget.spot.id,
        comment.text,
        parentId: target?.id,
        replyToUsername: target == null
            ? null
            : (target.username.isNotEmpty ? target.username : target.author),
      );
      GameState.instance.track('comment');
      comment.clear();
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        replyingTo = null;
        comments = widget.repo.comments(widget.spot.id);
        commentCount++;
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  bool get mine =>
      widget.repo.userId != null && spot.ownerId == widget.repo.userId;

  Future<void> ownerMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: const SpotIcon(Glyph.pencil, accent: yellow),
                title: const Text(
                  'Edit judul & cerita',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                onTap: () => Navigator.pop(context, 'edit'),
              ),
              ListTile(
                leading: const SpotIcon(
                  Glyph.close,
                  color: danger,
                  accent: coral,
                ),
                title: const Text(
                  'Hapus spot',
                  style: TextStyle(fontWeight: FontWeight.w900, color: danger),
                ),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') return edit();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus spot ini?'),
        content: const Text(
          'Foto, suka, dan komentarnya ikut terhapus. Tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.repo.deleteSpot(spot);
      widget.onChanged();
      if (!mounted) return;
      message(context, 'Spot dihapus.');
      Navigator.maybePop(context);
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  Future<void> guestMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: const SpotIcon(Glyph.flag, accent: danger),
                title: const Text(
                  'Laporkan spot',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                onTap: () => Navigator.pop(context, 'report'),
              ),
              ListTile(
                leading: const SpotIcon(
                  Glyph.close,
                  color: danger,
                  accent: coral,
                ),
                title: const Text(
                  'Blokir pengguna',
                  style: TextStyle(fontWeight: FontWeight.w900, color: danger),
                ),
                onTap: () => Navigator.pop(context, 'block'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') {
      await showReportSheet(
        context,
        widget.repo,
        targetType: 'post',
        targetId: spot.id,
        title: 'Laporkan spot',
      );
      return;
    }
    if (widget.repo.userId == null) {
      openAuth(context, widget.repo);
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Blokir pengguna ini?'),
        content: const Text(
          'Semua spot dan komentarnya tidak akan tampil lagi untukmu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Blokir', style: TextStyle(color: danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.repo.setBlocked(spot.ownerId, true);
      widget.onChanged();
      if (!mounted) return;
      message(context, 'Pengguna diblokir.');
      Navigator.maybePop(context);
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  Future<void> edit() async {
    final titleField = TextEditingController(text: spot.title);
    final storyField = TextEditingController(text: spot.story);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Edit spot', style: display(26, color: inkOf(context))),
              const SizedBox(height: 14),
              TextField(
                controller: titleField,
                maxLength: 100,
                decoration: const InputDecoration(hintText: 'Nama tempatnya'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: storyField,
                maxLength: 2000,
                minLines: 3,
                maxLines: 7,
                decoration: const InputDecoration(hintText: 'Ceritanya'),
              ),
              const SizedBox(height: 12),
              Chunky(
                expand: true,
                color: blue,
                onTap: () => Navigator.pop(context, true),
                child: const Text('Simpan'),
              ),
            ],
          ),
        ),
      ),
    );
    final newTitle = titleField.text.trim(), newStory = storyField.text.trim();
    titleField.dispose();
    storyField.dispose();
    if (saved != true || !mounted) return;
    if (newTitle.length < 3 || newStory.length < 5) {
      message(context, 'Judul minimal 3 huruf, cerita minimal 5 huruf.');
      return;
    }
    try {
      await widget.repo.updateSpot(spot.id, title: newTitle, story: newStory);
      if (!mounted) return;
      setState(() => spot = spot.copyWith(title: newTitle, story: newStory));
      widget.onChanged();
      message(context, 'Tersimpan.');
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  Future<void> removeComment(SpotComment c) async {
    try {
      await widget.repo.deleteComment(c.id);
      if (!mounted) return;
      setState(() {
        comments = widget.repo.comments(widget.spot.id);
        commentCount = (commentCount - 1).clamp(0, 1 << 30);
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = categoryOf(spot.category);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final body = ListView(
      padding: EdgeInsets.zero,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(36),
          ),
          child: Stack(
            children: [
              Hero(
                tag: 'media-${spot.id}',
                child: SpotGallery(
                  media: spot.media,
                  repo: widget.repo,
                  height: wide ? 460 : 420,
                ),
              ),
              Positioned(
                left: 16,
                top: MediaQuery.paddingOf(context).top + 10,
                child: GlassButton(
                  glyph: Glyph.back,
                  label: 'Kembali',
                  onTap: () => Navigator.maybePop(context),
                ),
              ),
              if (mine)
                Positioned(
                  right: 128,
                  top: MediaQuery.paddingOf(context).top + 10,
                  child: GlassButton(
                    glyph: Glyph.pencil,
                    label: 'Kelola spot',
                    onTap: ownerMenu,
                  ),
                )
              else
                Positioned(
                  right: 128,
                  top: MediaQuery.paddingOf(context).top + 10,
                  child: GlassButton(
                    glyph: Glyph.flag,
                    label: 'Laporkan atau blokir',
                    onTap: guestMenu,
                  ),
                ),
              Positioned(
                right: 72,
                top: MediaQuery.paddingOf(context).top + 10,
                child: GlassButton(
                  glyph: Glyph.share,
                  label: 'Bagikan',
                  onTap: () => shareSpot(context, widget.repo, spot),
                ),
              ),
              Positioned(
                right: 16,
                top: MediaQuery.paddingOf(context).top + 10,
                child: ListenableBuilder(
                  listenable: reactions,
                  builder: (context, _) => GlassButton(
                    glyph: Glyph.bookmark,
                    label: reactions.saved ? 'Hapus dari simpanan' : 'Simpan',
                    onTap: () async {
                      final ok = await reactions.toggle(
                        context,
                        widget.repo,
                        spot.id,
                        'save',
                      );
                      if (ok) widget.onChanged();
                      if (ok && context.mounted) {
                        message(
                          context,
                          reactions.saved
                              ? 'Tersimpan!'
                              : 'Dihapus dari simpanan',
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Rise(child: CategorySticker(category)),
                        const SizedBox(height: 14),
                        Rise(
                          index: 1,
                          child: Text(
                            spot.title,
                            style: display(32, color: inkOf(context), height: 1.05),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Rise(
                    index: 2,
                    child: Mascot(
                      kind: category.mascot,
                      size: 78,
                      mood: MascotMood.love,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Rise(
                index: 2,
                child: GestureDetector(
                  onTap: () => openProfile(context, widget.repo, spot.ownerId),
                  child: Row(
                    children: [
                      Avatar(
                        spot.author,
                        size: 30,
                        url: widget.repo.avatarUrl(spot.authorAvatar),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          spot.authorUsername.isEmpty
                              ? '${spot.author} · ${spot.city}'
                              : '@${spot.authorUsername} · ${spot.city}',
                          style: small.copyWith(
                            fontSize: 14,
                            color: mutedOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _TaggedRow(repo: widget.repo, postId: spot.id),
              const SizedBox(height: 18),
              Rise(
                index: 3,
                child: MentionText(
                  spot.story,
                  repo: widget.repo,
                  style: TextStyle(
                    height: 1.55,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: inkOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Rise(
                index: 4,
                child: Chunky(
                  expand: true,
                  color: mint,
                  label: 'Lihat rute',
                  onTap: () => openRoute(context, spot),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpotIcon(
                        Glyph.route,
                        size: 22,
                        color: Colors.white,
                        accent: Color(0xFF1E8F70),
                      ),
                      SizedBox(width: 8),
                      Text('Gas ke sini'),
                    ],
                  ),
                ),
              ),
              FutureBuilder<List<Spot>>(
                future: place,
                builder: (context, snapshot) {
                  final list = snapshot.data ?? const <Spot>[];
                  if (list.length < 2) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 26),
                    child: PlaceHighlights(
                      repo: widget.repo,
                      spot: spot,
                      spots: list,
                      onChanged: widget.onChanged,
                    ),
                  );
                },
              ),
              if (spot.storeId != null) ...[
                const SizedBox(height: 16),
                Rise(
                  index: 6,
                  child: _StoreTeaser(
                    repo: widget.repo,
                    storeId: spot.storeId!,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              Text('Obrolan', style: display(22, color: inkOf(context))),
              const SizedBox(height: 12),
              CommentsThread(
                future: comments,
                repo: widget.repo,
                onReply: (c) {
                  setState(() => replyingTo = c);
                  commentFocus.requestFocus();
                },
                onDelete: removeComment,
                onBlocked: () {
                  setState(() {
                    comments = widget.repo.comments(widget.spot.id);
                  });
                  widget.onChanged();
                },
              ),
              const SizedBox(height: 120),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: cardOf(context),
      body: ScrollRevealShell(
        maxWidth: 680,
        header: Row(
          children: [
            GlassButton(
              glyph: Glyph.back,
              label: 'Kembali',
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                spot.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: title.copyWith(fontSize: 16, color: inkOf(context)),
              ),
            ),
            const SizedBox(width: 8),
            GlassButton(
              glyph: Glyph.share,
              label: 'Bagikan',
              onTap: () => shareSpot(context, widget.repo, spot),
            ),
          ],
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: body,
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: CommentComposerBar(
                controller: comment,
                focusNode: commentFocus,
                sending: sending,
                replyingTo: replyingTo,
                onCancelReply: () => setState(() => replyingTo = null),
                onSend: send,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Daftar komentar bersarang (mendukung balas komentar) untuk Post, Destinasi, dan Reels.
class CommentsThread extends StatefulWidget {
  const CommentsThread({
    super.key,
    required this.future,
    required this.repo,
    required this.onReply,
    this.onDelete,
    this.onBlocked,
    this.dark = false,
  });

  final Future<List<SpotComment>> future;
  final SpotsRepository repo;
  final ValueChanged<SpotComment> onReply;
  final ValueChanged<SpotComment>? onDelete;
  final VoidCallback? onBlocked;
  final bool dark;

  @override
  State<CommentsThread> createState() => _CommentsThreadState();
}

class _CommentsThreadState extends State<CommentsThread> {
  final Map<String, ({int likes, bool liked})> _likeOverrides = {};
  final Set<String> _blockedUsers = {};

  Future<void> _toggleLike(SpotComment c) async {
    if (c.id.isEmpty) return;
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      return;
    }
    final current = _likeOverrides[c.id] ?? (likes: c.likes, liked: c.liked);
    final nextLiked = !current.liked;
    final nextLikes = (current.likes + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
    setState(() {
      _likeOverrides[c.id] = (likes: nextLikes, liked: nextLiked);
    });
    try {
      await widget.repo.setCommentLike(c.id, nextLiked);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _likeOverrides[c.id] = current;
      });
      message(context, friendlyError(e));
    }
  }

  Future<void> _commentMenu(SpotComment c) async {
    final targetName =
        c.username.isNotEmpty ? '@${c.username}' : c.author;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: const SpotIcon(Glyph.flag, accent: danger),
                title: const Text(
                  'Laporkan komentar',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                onTap: () => Navigator.pop(context, 'report'),
              ),
              if (c.userId.isNotEmpty)
                ListTile(
                  leading: const SpotIcon(
                    Glyph.close,
                    color: danger,
                    accent: coral,
                  ),
                  title: Text(
                    'Blokir $targetName',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: danger,
                    ),
                  ),
                  onTap: () => Navigator.pop(context, 'block'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') {
      await showReportSheet(
        context,
        widget.repo,
        targetType: 'comment',
        targetId: c.id,
        title: 'Laporkan komentar',
      );
      return;
    }
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Blokir $targetName?'),
        content: const Text(
          'Semua spot dan komentarnya tidak akan tampil lagi untukmu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Blokir', style: TextStyle(color: danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.repo.setBlocked(c.userId, true);
      if (!mounted) return;
      setState(() => _blockedUsers.add(c.userId));
      widget.onBlocked?.call();
      message(context, '$targetName diblokir.');
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SpotComment>>(
    future: widget.future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(
          friendlyError(snapshot.error!),
          style: const TextStyle(color: danger),
        );
      }
      if (!snapshot.hasData) {
        return const Shimmer(
          child: Column(
            children: [
              Bone(height: 54, radius: 20),
              SizedBox(height: 10),
              Bone(height: 54, radius: 20),
            ],
          ),
        );
      }
      final all = [
        for (final raw in snapshot.data!)
          if (!_blockedUsers.contains(raw.userId))
            () {
              final ov = _likeOverrides[raw.id];
              return ov == null
                  ? raw
                  : raw.copyWith(likes: ov.likes, liked: ov.liked);
            }(),
      ];
      if (all.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Masih sepi. Mulai obrolannya!',
            style: small.copyWith(
              color: widget.dark ? Colors.white70 : mutedOf(context),
            ),
          ),
        );
      }
      final byId = <String, SpotComment>{
        for (final c in all)
          if (c.id.isNotEmpty) c.id: c,
      };

      String rootIdOf(SpotComment c) {
        var cur = c;
        final seen = <String>{};
        while (cur.parentId != null &&
            cur.parentId!.isNotEmpty &&
            byId.containsKey(cur.parentId!) &&
            seen.add(cur.id)) {
          cur = byId[cur.parentId!]!;
        }
        return cur.id;
      }

      final children = <String, List<SpotComment>>{};
      final roots = <SpotComment>[];
      for (final c in all) {
        final pid = c.parentId;
        if (pid != null && pid.isNotEmpty && byId.containsKey(pid)) {
          final rid = rootIdOf(c);
          (children[rid] ??= []).add(c);
        } else {
          roots.add(c);
        }
      }

      Widget bubbleFor(SpotComment c, {bool nested = false}) => _Bubble(
        c,
        widget.repo,
        nested: nested,
        dark: widget.dark,
        onReply: () => widget.onReply(c),
        onLike: () => _toggleLike(c),
        onDelete:
            widget.onDelete != null &&
                c.id.isNotEmpty &&
                c.userId == widget.repo.userId
            ? () => widget.onDelete!(c)
            : null,
        onMenu: c.id.isNotEmpty && c.userId != widget.repo.userId
            ? () => _commentMenu(c)
            : null,
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, root) in roots.indexed) ...[
            Rise(index: i, from: 14, child: bubbleFor(root)),
            if ((children[root.id] ?? const <SpotComment>[]).isNotEmpty)
              Container(
                margin: const EdgeInsets.only(left: 16, bottom: 8),
                padding: const EdgeInsets.only(left: 14),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: widget.dark ? darkGlassBorder : lineOf(context),
                      width: 2,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final reply in (children[root.id]!).reversed)
                      bubbleFor(reply, nested: true),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}

/// Bilah input komentar + indikator balasan ("Membalas @username").
class CommentComposerBar extends StatelessWidget {
  const CommentComposerBar({
    super.key,
    required this.controller,
    required this.sending,
    required this.onSend,
    this.focusNode,
    this.replyingTo,
    this.onCancelReply,
    this.dark = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool sending, dark;
  final SpotComment? replyingTo;
  final VoidCallback onSend;
  final VoidCallback? onCancelReply;

  @override
  Widget build(BuildContext context) {
    final target = replyingTo;
    final darkMode = dark || isDark(context);
    final replyLabel = target == null
        ? ''
        : (target.username.isNotEmpty ? '@${target.username}' : target.author);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 12, 10),
      decoration: BoxDecoration(
        color: darkMode ? darkGlassFill : Colors.white,
        border: Border(
          top: BorderSide(color: darkMode ? darkGlassBorder : line, width: 1.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (target != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Membalas $replyLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: darkMode ? Colors.white : piko,
                      ),
                    ),
                  ),
                  Bouncy(
                    onTap: onCancelReply,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: SpotIcon(
                        Glyph.close,
                        size: 14,
                        color: darkMode ? Colors.white70 : muted,
                        tint: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  maxLength: 500,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  style: TextStyle(
                    color: darkMode ? Colors.white : ink,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: target == null
                        ? 'Tulis sesuatu…'
                        : 'Tulis balasan…',
                    hintStyle: TextStyle(color: darkMode ? Colors.white54 : muted),
                    fillColor: darkMode ? const Color(0xFF233054) : pale,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Chunky(
                onTap: sending ? null : onSend,
                color: piko,
                radius: 16,
                depth: 3,
                label: 'Kirim komentar',
                padding: const EdgeInsets.all(11),
                child: const SpotIcon(
                  Glyph.send,
                  size: 20,
                  color: Colors.white,
                  accent: Color(0xFF2A4BC6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
    this.comment,
    this.repo, {
    this.onDelete,
    this.onMenu,
    this.onReply,
    this.onLike,
    this.nested = false,
    this.dark = false,
  });
  final SpotComment comment;
  final SpotsRepository repo;
  final VoidCallback? onDelete, onMenu, onReply, onLike;
  final bool nested, dark;

  @override
  Widget build(BuildContext context) {
    final bubbleFill = dark
        ? const Color(0xFF222E50)
        : isDark(context)
        ? darkMuted
        : nested
        ? const Color(0xFFF6F8FE)
        : pale;
    final subtleInk = dark ? Colors.white60 : mutedOf(context);
    final bodyInk = dark ? Colors.white : inkOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: nested ? 6 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => openProfile(context, repo, comment.userId),
            child: Avatar(
              comment.author,
              size: nested ? 26 : 32,
              url: repo.avatarUrl(comment.avatar),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
                  decoration: BoxDecoration(
                    color: bubbleFill,
                    border: nested
                        ? Border.all(
                            color: dark ? darkGlassBorder : lineOf(context),
                            width: 1,
                          )
                        : null,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                      topLeft: Radius.circular(6),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              comment.username.isEmpty
                                  ? comment.author
                                  : '@${comment.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5,
                                color: bodyInk,
                              ),
                            ),
                          ),
                          if (comment.replyToUsername != null &&
                              comment.replyToUsername!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '@${comment.replyToUsername}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                  color: dark ? Colors.white60 : piko,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      MentionText(
                        comment.body,
                        repo: repo,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.38,
                          color: bodyInk,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (onReply != null) ...[
                        Semantics(
                          button: true,
                          label: 'Balas komentar',
                          child: Bouncy(
                            onTap: onReply,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Text(
                                'Balas',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: subtleInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (onLike != null)
                        Semantics(
                          button: true,
                          selected: comment.liked,
                          label: 'Suka komentar',
                          child: Bouncy(
                            onTap: onLike,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SpotIcon(
                                    Glyph.heart,
                                    size: 14,
                                    color: comment.liked
                                        ? edgeOf(coral)
                                        : subtleInk,
                                    accent: comment.liked
                                        ? coral
                                        : const Color(0xFFFFD6DD),
                                    tint: comment.liked,
                                  ),
                                  if (comment.likes > 0) ...[
                                    const SizedBox(width: 4),
                                    Text(
                                      '${comment.likes}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11.5,
                                        color: comment.liked ? coral : subtleInk,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onDelete != null)
            Semantics(
              button: true,
              label: 'Hapus komentar',
              child: Bouncy(
                onTap: onDelete,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 0, 8),
                  child: SpotIcon(
                    Glyph.close,
                    size: 17,
                    color: subtleInk,
                    tint: false,
                  ),
                ),
              ),
            )
          else if (onMenu != null)
            Semantics(
              button: true,
              label: 'Laporkan atau blokir komentar',
              child: Bouncy(
                onTap: onMenu,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 0, 8),
                  child: SpotIcon(
                    Glyph.flag,
                    size: 15,
                    color: subtleInk,
                    tint: false,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showReportSheet(
  BuildContext context,
  SpotsRepository repo, {
  required String targetType,
  required String targetId,
  String title = 'Laporkan',
}) async {
  if (repo.userId == null) {
    await openAuth(context, repo);
    return;
  }
  const reasons = [
    'Spam atau iklan',
    'Konten tidak pantas',
    'Informasi palsu',
    'Mengganggu atau melecehkan',
  ];
  final chosen = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: display(24, color: inkOf(context))),
            const SizedBox(height: 6),
            Text(
              'Pilih alasan laporan:',
              style: small.copyWith(color: mutedOf(context)),
            ),
            const SizedBox(height: 12),
            for (final r in reasons)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SpotIcon(Glyph.flag, size: 20, accent: danger),
                title: Text(
                  r,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () => Navigator.pop(context, r),
              ),
          ],
        ),
      ),
    ),
  );
  if (chosen == null || !context.mounted) return;
  try {
    await repo.reportContent(
      targetType: targetType,
      targetId: targetId,
      reason: chosen,
    );
    if (context.mounted) {
      message(context, 'Laporan dikirim. Terima kasih sudah menjaga Spots.');
    }
  } catch (e) {
    if (context.mounted) message(context, friendlyError(e));
  }
}

Future<void> openAuth(
  BuildContext context,
  SpotsRepository repo, {
  VoidCallback? onSuccess,
}) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  if (wide) {
    return showDialog<void>(
      context: context,
      barrierColor: ink.withValues(alpha: .36),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: AuthSheet(repo: repo, onSuccess: onSuccess, dialog: true),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => AuthSheet(repo: repo, onSuccess: onSuccess),
  );
}

class AuthSheet extends StatefulWidget {
  const AuthSheet({
    super.key,
    required this.repo,
    this.onSuccess,
    this.dialog = false,
  });
  final SpotsRepository repo;
  final VoidCallback? onSuccess;
  final bool dialog;
  @override
  State<AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<AuthSheet> {
  final name = TextEditingController();
  final username = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool register = false, busy = false, hidden = true, customUsername = false;
  String? error, info;

  @override
  void initState() {
    super.initState();
    name.addListener(_syncSuggestedUsername);
  }

  void _syncSuggestedUsername() {
    if (!register || customUsername) return;
    final clean = name.text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '.')
        .replaceAll(RegExp(r'[^a-z0-9_.]'), '');
    if (clean.isEmpty) {
      username.text = '';
      return;
    }
    username.text = clean.length > 20 ? clean.substring(0, 20) : clean;
  }

  @override
  void dispose() {
    name.dispose();
    username.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final cleanEmail = email.text.trim().toLowerCase();
    final cleanHandle = username.text.trim().toLowerCase().replaceAll('@', '');
    if (!cleanEmail.contains('@') ||
        password.text.length < 6 ||
        (register && name.text.trim().length < 2)) {
      setState(
        () => error = register
            ? 'Isi nama, username, email, dan sandi minimal 6 karakter.'
            : 'Isi email dan sandi yang benar.',
      );
      return;
    }
    if (register && !usernamePattern.hasMatch(cleanHandle)) {
      setState(
        () => error =
            'Username 3-20 karakter: huruf kecil, angka, titik, atau _.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      if (register) {
        final ready = await widget.repo.signUp(
          name.text,
          cleanEmail,
          password.text,
          username: cleanHandle,
        );
        if (!ready) {
          if (mounted) {
            setState(() {
              info = 'Cek email buat aktivasi, lalu masuk ya.';
              register = false;
            });
          }
          return;
        }
      } else {
        await widget.repo.signIn(cleanEmail, password.text);
      }
      widget.onSuccess?.call();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> googleSignIn() async {
    try {
      await widget.repo.signInWithGoogle();
      if (widget.repo.userId != null && mounted) {
        widget.onSuccess?.call();
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  InputDecoration _fieldDecoration({
    required String hint,
    required Glyph glyph,
    required Color accent,
    Widget? suffix,
  }) {
    final dark = isDark(context);
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: dark ? darkSurface2 : const Color(0xFFF3F7FE),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      prefixIcon: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: SpotIcon(
          glyph,
          size: 20,
          color: inkOf(context),
          accent: accent,
        ),
      ),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: dark ? darkGlassBorder : const Color(0xFFE3ECFA),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0xFF4A88FF), width: 1.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final dark = isDark(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF1D2948), Color(0xFF16203B), Color(0xFF11182C)]
              : const [Color(0xFFCDE3FF), Color(0xFFEAF3FF), Color(0xFFF9FBFF)],
          stops: const [0, .42, 1],
        ),
        borderRadius: widget.dialog
            ? BorderRadius.circular(34)
            : const BorderRadius.vertical(top: Radius.circular(36)),
        border: widget.dialog
            ? Border.all(
                color: dark ? darkGlassBorder : Colors.white,
                width: 1.5,
              )
            : null,
        boxShadow: widget.dialog
            ? [
                BoxShadow(
                  color: ink.withValues(alpha: .18),
                  blurRadius: 36,
                  offset: const Offset(0, 18),
                ),
              ]
            : null,
      ),
      child: SafeArea(
        top: false,
        bottom: !widget.dialog,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            widget.dialog ? 20 : 14,
            20,
            (widget.dialog ? 0.0 : MediaQuery.viewInsetsOf(context).bottom) +
                20,
          ),
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.dialog) ...[
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      // Baris judul bergaya Recenter: tombol bundar kiri, judul tengah, maskot kanan
                      Row(
                        children: [
                          if (canPop)
                            Bouncy(
                              onTap: () => Navigator.maybePop(context),
                              child: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: cardOf(context).withValues(alpha: .9),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: lineOf(context)),
                                  boxShadow: surfaceShadow,
                                ),
                                child: SpotIcon(
                                  Glyph.back,
                                  size: 18,
                                  color: inkOf(context),
                                  tint: false,
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 40, height: 40),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      register
                                          ? 'Buat Akun Baru'
                                          : 'Selamat Datang',
                                      style: title.copyWith(
                                        fontSize: 20,
                                        color: inkOf(context),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    register
                                        ? 'Mulai simpan dan bagikan spot favoritmu'
                                        : 'Lanjutkan petualanganmu di sekitar kota',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: small.copyWith(
                                      fontSize: 12,
                                      color: mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 40, height: 40),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // Kapsul pemilih Masuk / Daftar bergaya Recenter
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cardOf(context).withValues(alpha: .9),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: lineOf(context),
                            width: 1.5,
                          ),
                          boxShadow: surfaceShadow,
                        ),
                        child: Row(
                          children: [
                            for (final (isReg, label, glyph) in [
                              (false, 'Masuk', Glyph.sparkle),
                              (true, 'Daftar', Glyph.face),
                            ])
                              Expanded(
                                child: Semantics(
                                  selected: register == isReg,
                                  button: true,
                                  child: Bouncy(
                                    scale: .98,
                                    onTap: busy
                                        ? null
                                        : () => setState(() {
                                            register = isReg;
                                            error = null;
                                            info = null;
                                          }),
                                    child: AnimatedContainer(
                                      duration: motionTime(context, motionPage),
                                      curve: motionCurve,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: register == isReg
                                            ? const LinearGradient(
                                                colors: [
                                                  Color(0xFF69A8FF),
                                                  Color(0xFF3E7BF6),
                                                ],
                                              )
                                            : null,
                                        borderRadius: BorderRadius.circular(99),
                                        boxShadow: register == isReg
                                            ? const [
                                                BoxShadow(
                                                  color: Color(0x333E7BF6),
                                                  blurRadius: 12,
                                                  offset: Offset(0, 4),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            SpotIcon(
                                              glyph,
                                              size: 16,
                                              color: register == isReg
                                                  ? Colors.white
                                                  : inkOf(context),
                                              tint: false,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              label,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 14,
                                                color: register == isReg
                                                    ? Colors.white
                                                    : inkOf(context),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Kartu formulir bersih dengan tepi kaca
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: cardOf(context).withValues(alpha: .94),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: lineOf(context),
                            width: 1.5,
                          ),
                          boxShadow: surfaceShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AnimatedSize(
                              duration: motionTime(context, motionPage),
                              curve: motionCurve,
                              child: register
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        TextField(
                                          controller: name,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          autofillHints: const [
                                            AutofillHints.nickname,
                                          ],
                                          decoration: _fieldDecoration(
                                            hint: 'Nama panggilan',
                                            glyph: Glyph.face,
                                            accent: mint,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        TextField(
                                          controller: username,
                                          autocorrect: false,
                                          autofillHints: const [
                                            AutofillHints.username,
                                          ],
                                          onChanged: (_) =>
                                              customUsername = true,
                                          decoration: _fieldDecoration(
                                            hint: 'Username unik (mis. rara.sby)',
                                            glyph: Glyph.compass,
                                            accent: piko,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                      ],
                                    )
                                  : const SizedBox(width: double.infinity),
                            ),
                            TextField(
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: _fieldDecoration(
                                hint: 'Alamat email',
                                glyph: Glyph.chat,
                                accent: sky,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: password,
                              obscureText: hidden,
                              onSubmitted: (_) => submit(),
                              autofillHints: [
                                register
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              decoration: _fieldDecoration(
                                hint: 'Kata sandi',
                                glyph: Glyph.shield,
                                accent: yellow,
                                suffix: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: TextButton(
                                    onPressed: () =>
                                        setState(() => hidden = !hidden),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(52, 34),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    child: Text(
                                      hidden ? 'Tampil' : 'Sembunyi',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                        color: blue,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 200),
                              child: error == null && info == null
                                  ? const SizedBox(width: double.infinity)
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: error != null
                                              ? const Color(0xFFFFEEF1)
                                              : const Color(0xFFEDF4FF),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: Text(
                                          error ?? info!,
                                          style: TextStyle(
                                            color: error != null
                                                ? danger
                                                : blue,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 16),
                            // Tombol biru penuh menyeluruh tanpa ikon pesawat
                            Semantics(
                              button: true,
                              enabled: !busy,
                              child: Bouncy(
                                onTap: busy ? null : submit,
                                scale: .97,
                                child: Container(
                                  height: 52,
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF69A8FF),
                                        Color(0xFF3E7BF6),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(99),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x363E7BF6),
                                        blurRadius: 16,
                                        offset: Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    busy
                                        ? 'Memproses…'
                                        : register
                                        ? 'Buat Akun'
                                        : 'Masuk',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (widget.repo.isDemo && !register)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Bouncy(
                            onTap: busy
                                ? null
                                : () {
                                    email.text = 'admin@spots.id';
                                    password.text = 'admin123';
                                    submit();
                                  },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3EEFF),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: grape.withValues(alpha: .32),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SpotIcon(
                                    Glyph.shield,
                                    size: 16,
                                    color: grape,
                                    accent: grape,
                                  ),
                                  SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Masuk Demo Admin ACC Toko',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: grape,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      // Pil putih bersih untuk Google (gaya tombol Surprise me di Recenter)
                      Bouncy(
                        onTap: busy ? null : googleSignIn,
                        scale: .98,
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .94),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: Colors.white, width: 1.5),
                            boxShadow: surfaceShadow,
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              GoogleMark(size: 18),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Lanjut dengan Google',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreTeaser extends StatefulWidget {
  const _StoreTeaser({required this.repo, required this.storeId});
  final SpotsRepository repo;
  final String storeId;
  @override
  State<_StoreTeaser> createState() => _StoreTeaserState();
}

class _StoreTeaserState extends State<_StoreTeaser> {
  late final Future<(Store?, List<Product>)> data = () async {
    final results = await Future.wait([
      widget.repo.store(widget.storeId),
      widget.repo.products(widget.storeId),
    ]);
    return (
      results[0] as Store?,
      (results[1] as List<Product>).where((p) => p.active).toList(),
    );
  }();

  @override
  Widget build(BuildContext context) => FutureBuilder<(Store?, List<Product>)>(
    future: data,
    builder: (context, snapshot) {
      final store = snapshot.data?.$1;
      if (store == null) return const SizedBox.shrink();
      final products = snapshot.data!.$2;
      return Bouncy(
        scale: .97,
        onTap: () => openStore(context, widget.repo, store.id, initial: store),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark(context)
                ? const Color(0xFF282436)
                : const Color(0xFFFFF4D6),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: isDark(context)
                  ? darkGlassBorder
                  : const Color(0xFFFFE19A),
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SpotIcon(Glyph.bag, size: 30, accent: yellow),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Belanja di sini',
                          style: display(20, color: inkOf(context)),
                        ),
                        Text(
                          store.onlineOrders
                              ? '${products.length} produk · bisa pesan online'
                              : 'Beli di lokasi',
                          style: small.copyWith(
                            fontSize: 12.5,
                            color: mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Transform.rotate(
                    angle: 3.1416,
                    child: SpotIcon(
                      Glyph.back,
                      size: 20,
                      color: inkOf(context),
                      tint: false,
                    ),
                  ),
                ],
              ),
              if (products.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final p in products.take(3))
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: AspectRatio(
                                  aspectRatio: 1,
                                  child: ProductImage(
                                    product: p,
                                    repo: widget.repo,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                rupiah(p.price),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                  color: Color(0xFFD9541E),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// "Bareng @teman" di bawah penulis spot.
class _TaggedRow extends StatelessWidget {
  const _TaggedRow({required this.repo, required this.postId});
  final SpotsRepository repo;
  final String postId;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<UserProfile>>(
    future: repo.taggedUsers(postId),
    builder: (context, snapshot) {
      final people = snapshot.data ?? const [];
      if (people.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Bareng', style: small.copyWith(color: mutedOf(context))),
            for (final person in people)
              Bouncy(
                onTap: () => openProfile(context, repo, person.id),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                  decoration: BoxDecoration(
                    color: surface2Of(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Avatar(
                        person.displayName,
                        size: 22,
                        url: repo.avatarUrl(person.avatarPath),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '@${person.username}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                          color: blue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
