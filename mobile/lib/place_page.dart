import 'package:flutter/material.dart';

import 'game.dart';
import 'profile_page.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'ui/motion.dart';
import 'ui/piko.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

/// Satu foto dari dokumentasi sebuah tempat, beserta spot asalnya.
typedef PlacePhoto = ({Spot spot, SpotMedia media});

/// Foto dari semua dokumentasi di satu tempat, diurutkan dari spot paling
/// viral (memperhitungkan umur unggahan). Hanya foto supaya sorotan ringan.
List<PlacePhoto> rankedPhotos(List<Spot> spots, {int limit = 10}) {
  final sorted = [...spots]
    ..sort((a, b) => b.viralScore().compareTo(a.viralScore()));
  final out = <PlacePhoto>[];
  for (final spot in sorted) {
    for (final media in spot.media) {
      if (media.type != 'image') continue;
      out.add((spot: spot, media: media));
      if (out.length == limit) return out;
    }
  }
  return out;
}

/// Semua media (foto dan video) dari seluruh pengunjung sebuah tempat,
/// diurutkan dari spot paling viral.
List<PlacePhoto> allPlaceMedia(
  List<Spot> spots, {
  String? mediaType,
}) {
  final sorted = [...spots]
    ..sort((a, b) => b.viralScore().compareTo(a.viralScore()));
  return [
    for (final spot in sorted)
      for (final media in spot.media)
        if (mediaType == null || media.type == mediaType)
          (spot: spot, media: media),
  ];
}

Future<void> openPlace(
  BuildContext context, {
  required SpotsRepository repo,
  required Spot from,
  required List<Spot> spots,
  required VoidCallback onChanged,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) =>
        PlacePage(repo: repo, from: from, initial: spots, onChanged: onChanged),
  ),
);

/// Sorotan di halaman detail: 10 foto paling viral dari semua orang yang
/// mendokumentasikan tempat ini. Hanya muncul bila ada lebih dari satu
/// dokumentasi.
class PlaceHighlights extends StatelessWidget {
  const PlaceHighlights({
    super.key,
    required this.repo,
    required this.spot,
    required this.spots,
    required this.onChanged,
  });
  final SpotsRepository repo;
  final Spot spot;
  final List<Spot> spots;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    if (spots.length < 2) return const SizedBox.shrink();
    final photos = rankedPhotos(spots);
    final people = spots.map((s) => s.ownerId).toSet().length;
    void open() => openPlace(
      context,
      repo: repo,
      from: spot,
      spots: spots,
      onChanged: onChanged,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dokumentasi tempat ini',
                    style: display(22, color: inkOf(context)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${spots.length} dokumentasi dari $people orang',
                    style: small.copyWith(color: mutedOf(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Bouncy(
              onTap: open,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Lihat semua',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: blue,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => Rise(
              index: i,
              from: 12,
              child: _PhotoTile(
                photo: photos[i],
                repo: repo,
                onTap: open,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.photo,
    required this.repo,
    required this.onTap,
  });
  final PlacePhoto photo;
  final SpotsRepository repo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Foto dari ${photo.spot.author}',
    child: Bouncy(
      onTap: onTap,
      scale: .96,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          width: 108,
          height: 132,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AbsorbPointer(
                child: SpotGallery(
                  media: [photo.media],
                  repo: repo,
                  height: 132,
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x99000000)],
                  ),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Row(
                  children: [
                    Avatar(
                      photo.spot.author,
                      size: 20,
                      url: repo.avatarUrl(photo.spot.authorAvatar),
                    ),
                    const SizedBox(width: 5),
                    const SpotIcon(
                      Glyph.heart,
                      size: 13,
                      color: Colors.white,
                      tint: false,
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        compact(photo.spot.likes),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Semua dokumentasi satu tempat dari semua pengunggah, dari yang paling
/// viral ke yang paling sepi.
class PlacePage extends StatefulWidget {
  const PlacePage({
    super.key,
    required this.repo,
    required this.from,
    required this.initial,
    required this.onChanged,
  });
  final SpotsRepository repo;
  final Spot from;
  final List<Spot> initial;
  final VoidCallback onChanged;

  @override
  State<PlacePage> createState() => _PlacePageState();
}

class _PlacePageState extends State<PlacePage> {
  late List<Spot> spots = _sorted(widget.initial);
  int viewMode = 0; // 0: cerita per pengunjung, 1: galeri foto & video bersama
  final comment = TextEditingController();
  final commentFocus = FocusNode();
  late Future<List<SpotComment>> comments = widget.repo.comments(_discussionSpotId);
  bool sending = false;
  SpotComment? replyingTo;

  String get _discussionSpotId =>
      spots.isNotEmpty ? spots.first.id : widget.from.id;

  static List<Spot> _sorted(List<Spot> list) =>
      [...list]..sort((a, b) => b.viralScore().compareTo(a.viralScore()));

  @override
  void dispose() {
    comment.dispose();
    commentFocus.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    final id = widget.from.placeId;
    if (id == null) return;
    try {
      final found = await widget.repo.placeSpots(id);
      if (mounted) {
        setState(() {
          spots = _sorted(found);
          comments = widget.repo.comments(_discussionSpotId);
        });
      }
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  Future<void> sendComment() async {
    if (comment.text.trim().isEmpty) return;
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      return;
    }
    setState(() => sending = true);
    final target = replyingTo;
    try {
      await widget.repo.addComment(
        _discussionSpotId,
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
        comments = widget.repo.comments(_discussionSpotId);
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
      setState(() => comments = widget.repo.comments(_discussionSpotId));
      widget.onChanged();
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = categoryOf(widget.from.category);
    final people = spots.map((s) => s.ownerId).toSet().length;
    final mediaItems = allPlaceMedia(spots);
    final photoCount = mediaItems.where((m) => m.media.type == 'image').length;
    final videoCount = mediaItems.where((m) => m.media.type == 'video').length;
    return Scaffold(
      backgroundColor: bgOf(context),
      body: SpotsBackdrop(
        child: ScrollRevealShell(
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
                  widget.from.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: title.copyWith(fontSize: 16, color: inkOf(context)),
                ),
              ),
            ],
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: RefreshIndicator(
                  onRefresh: reload,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
                    children: [
                      Row(
                        children: [
                          GlassButton(
                            glyph: Glyph.back,
                            label: 'Kembali',
                            onTap: () => Navigator.maybePop(context),
                          ),
                          const Spacer(),
                          Mascot(kind: category.mascot, size: 52),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: CategorySticker(category),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.from.title,
                        style: display(30, color: inkOf(context), height: 1.05),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (widget.from.city.isNotEmpty) widget.from.city,
                          '$photoCount foto',
                          if (videoCount > 0) '$videoCount video',
                          '${spots.length} cerita dari $people orang',
                        ].join(' · '),
                        style: small.copyWith(
                          fontSize: 13.5,
                          color: mutedOf(context),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FrostedSurface(
                        radius: 20,
                        sigma: 14,
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            for (final (i, label) in [
                              (0, 'Cerita (${spots.length})'),
                              (1, 'Galeri bersama (${mediaItems.length})'),
                            ])
                              Expanded(
                                child: Semantics(
                                  selected: viewMode == i,
                                  button: true,
                                  child: Bouncy(
                                    scale: .98,
                                    onTap: () => setState(() => viewMode = i),
                                    child: AnimatedContainer(
                                      duration: motionTime(context, motionQuick),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 9,
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: viewMode == i
                                            ? piko
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Text(
                                        label,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                          color: viewMode == i
                                              ? Colors.white
                                              : inkOf(context),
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
                      if (spots.isEmpty)
                        const EmptyState(
                          title: 'Belum ada\ndokumentasi.',
                          mood: PikoMood.wow,
                          kind: MascotKind.pino,
                        )
                      else if (viewMode == 1)
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 210,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: .84,
                              ),
                          itemCount: mediaItems.length,
                          itemBuilder: (context, i) => _PhotoTile(
                            photo: mediaItems[i],
                            repo: widget.repo,
                            onTap: () => openSpot(
                              context,
                              mediaItems[i].spot,
                              widget.repo,
                              () {
                                widget.onChanged();
                                reload();
                              },
                            ),
                          ),
                        )
                      else
                        for (final (i, spot) in spots.indexed)
                          Rise(
                            index: i,
                            from: 14,
                            child: _Documentation(
                              spot: spot,
                              repo: widget.repo,
                              current: spot.id == widget.from.id,
                              onOpen: () =>
                                  openSpot(context, spot, widget.repo, () {
                                    widget.onChanged();
                                    reload();
                                  }),
                            ),
                          ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        decoration: BoxDecoration(
                          color: cardOf(context),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: lineOf(context), width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Obrolan tempat',
                              style: display(20, color: inkOf(context)),
                            ),
                            const SizedBox(height: 10),
                            CommentsThread(
                              future: comments,
                              repo: widget.repo,
                              onReply: (c) {
                                setState(() => replyingTo = c);
                                commentFocus.requestFocus();
                              },
                              onDelete: removeComment,
                              onBlocked: reload,
                            ),
                          ],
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
                onSend: sendComment,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Documentation extends StatelessWidget {
  const _Documentation({
    required this.spot,
    required this.repo,
    required this.current,
    required this.onOpen,
  });
  final Spot spot;
  final SpotsRepository repo;
  final bool current;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: current ? piko : line, width: 2),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: Bouncy(
                  onTap: () => openProfile(context, repo, spot.ownerId),
                  child: Row(
                    children: [
                      Avatar(
                        spot.author,
                        size: 30,
                        url: repo.avatarUrl(spot.authorAvatar),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              spot.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (spot.authorUsername.isNotEmpty)
                              Text(
                                '@${spot.authorUsername}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: small.copyWith(fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (current)
                const Pill(
                  color: Color(0xFFEDF1FF),
                  child: Text('Sedang dilihat'),
                ),
            ],
          ),
        ),
        Bouncy(
          onTap: onOpen,
          scale: .99,
          child: SpotGallery(media: spot.media, repo: repo, height: 240),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                spot.story,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF2E3A64),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Count(Glyph.heart, coral, compact(spot.likes)),
                  _Count(Glyph.bookmark, caramel, compact(spot.saves)),
                  _Count(Glyph.chat, piko, compact(spot.comments)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Count extends StatelessWidget {
  const _Count(this.glyph, this.color, this.value);
  final Glyph glyph;
  final Color color;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SpotIcon(glyph, size: 17, accent: color),
      const SizedBox(width: 4),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
    ],
  );
}
