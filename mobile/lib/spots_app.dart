import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'create_spot_screen.dart';
import 'demo_repository.dart';
import 'game.dart';
import 'market_screens.dart';
import 'people_page.dart';
import 'profile_page.dart';
import 'reels.dart';
import 'settings_page.dart';
import 'share.dart';
import 'seller_screens.dart';
import 'route_page.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'welcome.dart';
import 'ui/map_pin.dart';
import 'ui/motion.dart';
import 'ui/piko.dart';
import 'ui/preferences.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

class SpotsApp extends StatefulWidget {
  const SpotsApp({super.key, required this.configured, this.demo = false});
  final bool configured, demo;

  @override
  State<SpotsApp> createState() => _SpotsAppState();
}

class _SpotsAppState extends State<SpotsApp> {
  late SpotsRepository? repo = widget.demo
      ? DemoSpotsRepository()
      : widget.configured
      ? SpotsRepository(Supabase.instance.client)
      : null;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppPreferences.instance,
    builder: (context, _) => MaterialApp(
      title: 'Spots',
      navigatorKey: rootNavigator,
      debugShowCheckedModeBanner: false,
      theme: spotsTheme(),
      darkTheme: spotsDarkTheme(),
      themeMode: AppPreferences.instance.darkMode
          ? ThemeMode.dark
          : ThemeMode.light,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(maxScaleFactor: 1.3),
          ),
          child: child!,
        );
      },
      home: repo == null
          ? SetupScreen(
              onDemo: () => setState(() => repo = DemoSpotsRepository()),
            )
          : SpotsShell(repo: repo!),
    ),
  );
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.onDemo});
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              children: [
                SvgPicture.asset('assets/logo.svg', width: 190),
                const SizedBox(height: 26),
                const MascotCrew(size: 76, mood: MascotMood.laugh),
                const SizedBox(height: 22),
                Text(
                  'Tempat seru\nlagi nunggu.',
                  textAlign: TextAlign.center,
                  style: display(36),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Sambungkan Supabase lewat config.json, atau intip dulu pakai data contoh.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: muted,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                Chunky(
                  expand: true,
                  color: coral,
                  onTap: onDemo,
                  child: const Text('Coba mode demo'),
                ),
                const SizedBox(height: 18),
                const SelectableText(
                  'flutter run --dart-define-from-file=config.json',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: blue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tab {
  const _Tab(this.label, this.glyph, this.color, this.index);
  final String label;
  final Glyph glyph;
  final Color color;
  final int index;
}

// Indeks tab: 0 Beranda, 1 Jelajah, 2 Peta, 3 Reels, 4 Market, 5 Profil.
const _tabs = [
  _Tab('Beranda', Glyph.home, coral, 0),
  _Tab('Jelajah', Glyph.compass, caramel, 1),
  _Tab('Peta', Glyph.map, mint, 2),
  _Tab('Reels', Glyph.play, piko, 3),
  _Tab('Market', Glyph.bag, yellow, 4),
  _Tab('Profil', Glyph.face, grape, 5),
];

class SpotsShell extends StatefulWidget {
  const SpotsShell({super.key, required this.repo});
  final SpotsRepository repo;
  @override
  State<SpotsShell> createState() => _SpotsShellState();
}

class _SpotsShellState extends State<SpotsShell> {
  SpotsRepository get repo => widget.repo;
  final mapController = MapController();
  final carousel = PageController(viewportFraction: .84);
  final search = TextEditingController();
  List<Spot> spots = [], mine = [], saved = [];
  Position? position;
  int tab = 0, focused = -1, reelStart = 0, profileView = 0, exploreMode = 0;
  String? expandedClusterSpotId;
  String? category;
  bool loading = true, locating = false, locationDenied = false;
  bool farAway = false;
  bool mapFilterOpen = false;
  String? error;
  StreamSubscription<void>? authSubscription;
  Timer? debounce;
  final _feedScroll = ScrollController();
  int request = 0;
  int _navRefreshSeq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(AppPreferences.instance.load());
    GameState.instance.bind(repo);
    authSubscription = repo.authChanges.listen((_) {
      GameState.instance.bind(repo);
      if (mounted) refresh(silent: true);
      syncStreak();
      if (repo.userId != null) {
        GameState.instance.load();
        GameState.instance.syncFromServer();
      }
    });
    unawaited(refresh());
    locate();
    onShareAchievement = shareAchievement;
    GameState.instance.load().then((_) {
      syncStreak();
      GameState.instance.syncFromServer();
      welcome();
    });
  }

  /// Simpan streak ke profil supaya teman bisa melihatnya.
  Future<void> syncStreak() async {
    final streak = GameState.instance.streak;
    if (repo.userId == null || streak == 0) return;
    try {
      await repo.syncStreak(streak);
    } catch (_) {}
  }

  Future<void> welcome() async {
    final game = GameState.instance;
    if (!mounted) return;
    if (repo.userId == null) {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => WelcomePage(
            repo: repo,
            onDone: () {
              game.markOnboarded();
              Navigator.of(context).maybePop();
            },
          ),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );
    }
    await openIncoming();
  }

  /// Membuka spot, toko, atau undangan dari tautan yang dibagikan.
  Future<void> openIncoming() async {
    final link = parseIncoming(Uri.base);
    if (link == null || !mounted) return;
    switch (link.kind) {
      case 's':
        try {
          final spot = await repo.spotById(link.value);
          if (spot != null && mounted) open(spot);
        } catch (_) {}
      case 't':
        await openStore(context, repo, link.value);
      case 'u':
        await openProfileByUsername(context, repo, link.value);
      default:
        if (GameState.instance.claimInvite(link.value) && mounted) {
          message(context, 'Kamu datang lewat undangan teman. +30 XP!');
        }
    }
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    debounce?.cancel();
    search.dispose();
    carousel.dispose();
    _feedScroll.dispose();
    mapController.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('GPS tidak aktif.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('Izin lokasi belum diberikan.');
      }
      final found = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      setState(() {
        position = found;
        locationDenied = false;
      });
      if (tab == 2) {
        mapController.move(LatLng(found.latitude, found.longitude), 12);
      }
    } catch (_) {
      if (mounted) setState(() => locationDenied = true);
    } finally {
      if (mounted) setState(() => locating = false);
    }
    await refresh(silent: spots.isNotEmpty);
  }

  Future<void> refresh({bool silent = false}) async {
    if (!mounted) return;
    final ticket = ++request;
    if (tab == 4) {
      setState(() => loading = false);
      return;
    }
    setState(() {
      if (!silent) loading = true;
      error = null;
    });
    try {
      if (tab == 5) {
        if (repo.userId == null) {
          mine = [];
          saved = [];
        } else {
          final results = await Future.wait([
            repo.feed(mode: 'mine'),
            repo.feed(mode: 'saved'),
          ]);
          if (ticket != request || !mounted) return;
          setState(() {
            mine = results[0];
            saved = results[1];
          });
        }
      } else {
        final near = (tab == 0 || tab == 2) && position != null;
        var found = await repo.feed(
          lat: position?.latitude,
          lng: position?.longitude,
          mode: near ? 'near' : 'popular',
          category: tab == 3 ? null : category,
          query: tab == 1 ? search.text.trim() : null,
        );
        // Belum ada spot di sekitar: tampilkan yang lagi ramai di kota lain.
        final fallback = near && found.isEmpty;
        if (fallback) {
          found = await repo.feed(
            lat: position?.latitude,
            lng: position?.longitude,
            mode: 'popular',
            category: category,
          );
        }
        if (ticket != request || !mounted) return;
        setState(() {
          farAway = fallback && found.isNotEmpty;
          spots = found;
          focused = -1;
          expandedClusterSpotId = null;
        });
      }
    } catch (e) {
      if (ticket == request && mounted) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (ticket == request && mounted) setState(() => loading = false);
    }
  }

  void chooseTab(int index) {
    if (index == tab) {
      HapticFeedback.selectionClick();
      setState(() {
        _navRefreshSeq++;
        if (index == 2) {
          focused = -1;
          expandedClusterSpotId = null;
          mapFilterOpen = false;
        }
      });
      if ((index == 0 || index == 1) && _feedScroll.hasClients) {
        if (calm(context)) {
          _feedScroll.jumpTo(0);
        } else {
          _feedScroll.animateTo(
            0,
            duration: motionPage,
            curve: easyEaseCurve,
          );
        }
      }
      if (index == 0 || index == 1 || index == 2 || index == 3) {
        refresh();
      }
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      tab = index;
      category = null;
      exploreMode = 0;
      mapFilterOpen = false;
      search.clear();
      if (index == 3) reelStart = 0;
    });
    refresh();
  }

  void chooseCategory(String? value) {
    setState(() => category = value);
    refresh();
  }

  Future<void> create() async {
    if (repo.userId == null) {
      await openAuth(context, repo);
      if (repo.userId == null || !mounted) return;
    }
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CreateSpotScreen(repo: repo, position: position),
      ),
    );
    if (created == true && mounted) {
      GameState.instance.track('post');
      setState(() {
        tab = 5;
        profileView = 0;
      });
      refresh();
    }
  }

  void open(Spot spot) =>
      openSpot(context, spot, repo, () => refresh(silent: true));

  void rememberReaction(Spot updated) {
    if (!mounted) return;
    setState(() {
      spots = [
        for (final spot in spots) spot.id == updated.id ? updated : spot,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final page = AnimatedSwitcher(
      duration: motionTime(context, motionPage),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          for (final child in previous)
            ExcludeSemantics(
              child: ExcludeFocus(
                child: IgnorePointer(
                  child: TickerMode(enabled: false, child: child),
                ),
              ),
            ),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .02),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(tab),
        child: TickerMode(
          enabled: TickerMode.valuesOf(context).enabled,
          child: _content(wide),
        ),
      ),
    );
    if (wide) {
      return Scaffold(
        body: SpotsBackdrop(
          market: tab == 4,
          child: Row(
            children: [
              _SideRail(
                tab: tab,
                onTab: chooseTab,
                onCreate: create,
                repo: repo,
              ),
              Expanded(child: page),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      extendBody: true,
      body: page,
      bottomNavigationBar: _FloatingNav(
        tab: tab,
        onTab: chooseTab,
        onCreate: create,
        dark: tab == 3 || isDark(context),
      ),
    );
  }

  Widget _content(bool wide) => switch (tab) {
    2 => _map(wide),
    3 => ReelsView(
      key: ValueKey('reels-$reelStart'),
      spots: spots,
      repo: repo,
      loading: loading,
      refreshTick: _navRefreshSeq,
      initialIndex: spots.isEmpty ? 0 : reelStart.clamp(0, spots.length - 1),
      bottomInset: wide ? 0 : 72 + MediaQuery.paddingOf(context).bottom,
      onChanged: () => refresh(silent: true),
      onOpenStore: (id) => openStore(context, repo, id),
    ),
    4 => MarketTab(
      repo: repo,
      refreshTick: _navRefreshSeq,
      onOpenProfile: wide ? null : () => chooseTab(5),
    ),
    5 => _profile(wide),
    _ => _feed(wide),
  };

  // ---------- Beranda & Jelajah ----------

  Widget _feed(bool wide) {
    final explore = tab == 1;
    final top = MediaQuery.paddingOf(context).top;
    final feed = RefreshIndicator(
      color: piko,
      onRefresh: refresh,
      edgeOffset: top,
      child: CustomScrollView(
        key: PageStorageKey('feed-$explore'),
        controller: _feedScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: top + 8),
                    if (explore)
                      _exploreHeader(wide)
                    else ...[
                      _topBar(wide),
                      _greeting(wide),
                    ],
                    if (!explore || exploreMode == 0) ...[
                      const SizedBox(height: 12),
                      ExpandableCategoryBar(
                        selected: category,
                        onSelected: chooseCategory,
                      ),
                      SectionTitle(
                        explore
                            ? (search.text.isEmpty ? 'Lagi rame' : 'Hasil cari')
                            : farAway
                            ? 'Lagi rame di kota lain'
                            : position != null
                            ? 'Dekat kamu'
                            : 'Buat kamu',
                        trailing: explore ? null : const _DekatMascot(),
                      ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: PeopleSearchList(
                              repo: repo,
                              controller: search,
                              shrinkWrap: true,
                            ),
                          ),
                        ),
                      ),
                    if (error != null && (!explore || exploreMode == 0))
                      Notice(error!, onRetry: refresh),
                  ],
                ),
              ),
            ),
          ),
          if (!explore || exploreMode == 0)
            if (loading)
              SliverToBoxAdapter(
                child: SpotsAdaptiveLoader(
                  loading: true,
                  skeleton: _skeleton(wide),
                  child: const SizedBox.shrink(),
                ),
              )
            else if (error == null && spots.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  title: explore
                      ? 'Belum ketemu.\nCoba kata lain?'
                      : 'Sekitar sini\nmasih sepi.',
                  action: explore ? null : 'Jadi yang pertama',
                  onAction: create,
                  mood: explore ? PikoMood.wow : PikoMood.sleepy,
                  kind: explore ? MascotKind.gugu : MascotKind.pino,
                  color: coral,
                ),
              )
            else
              _cards(spots, wide),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
    final wrapped = ScrollRevealShell(
      maxWidth: 1100,
      header: explore
          ? _exploreStickyBar(wide)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _topBar(wide),
                ExpandableCategoryBar(
                  selected: category,
                  onSelected: chooseCategory,
                ),
              ],
            ),
      child: feed,
    );
    return wide ? wrapped : SpotsBackdrop(market: explore, child: wrapped);
  }

  Widget _cards(List<Spot> items, bool wide) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final columns = wide && constraints.crossAxisExtent >= 1220
          ? 3
          : wide && constraints.crossAxisExtent >= 860
          ? 2
          : 1;
      final contentWidth = math.min(
        constraints.crossAxisExtent,
        columns == 3
            ? 1160.0
            : columns == 2
            ? 1040.0
            : 580.0,
      );
      final inset = ((constraints.crossAxisExtent - contentWidth) / 2 + 16)
          .clamp(16.0, 240.0);
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        sliver: SliverList.builder(
          addAutomaticKeepAlives: false,
          itemCount: (items.length / columns).ceil(),
          itemBuilder: (context, row) => Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var column = 0; column < columns; column++) ...[
                  if (column > 0) const SizedBox(width: 20),
                  Expanded(
                    child: row * columns + column >= items.length
                        ? const SizedBox()
                        : RepaintBoundary(
                            child: Rise(
                              index: row,
                              child: SpotCard(
                                key: ValueKey(items[row * columns + column].id),
                                spot: items[row * columns + column],
                                repo: repo,
                                onReactionChanged: rememberReaction,
                                onChanged: () => refresh(silent: true),
                                onOpen: () =>
                                    open(items[row * columns + column]),
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _skeleton(bool wide) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Shimmer(
          child: Column(
            children: List.generate(
              2,
              (_) => Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cardOf(context),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: lineOf(context)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Bone(height: 300, radius: 25),
                    SizedBox(height: 14),
                    Bone(width: 220, height: 20),
                    SizedBox(height: 10),
                    Bone(width: 140, height: 14),
                    SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _topBar(bool wide) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
    child: Row(
      children: [
        Expanded(
          child: Tooltip(
            message: 'Jelajah',
            child: Semantics(
              button: true,
              label: 'Jelajah',
              child: Bouncy(
                scale: .98,
                onTap: () => chooseTab(1),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: cardOf(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      SpotIcon(
                        Glyph.search,
                        size: 19,
                        color: mutedOf(context),
                        accent: yellow,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Cari tempat atau teman…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: mutedOf(context),
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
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
        const SizedBox(width: 10),
        _RoundButton(
          glyph: Glyph.face,
          label: 'Profil',
          accent: grape,
          onTap: () => chooseTab(5),
        ),
      ],
    ),
  );

  Widget _exploreStickyBar(bool wide) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          if (!wide) ...[
            GlassButton(
              glyph: Glyph.back,
              label: 'Kembali',
              onTap: () => chooseTab(0),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                if (exploreMode == 0) refresh();
              },
              onChanged: (_) {
                if (exploreMode != 0) return;
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 450), refresh);
              },
              style: const TextStyle(fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                hintText: exploreMode == 1
                    ? 'Cari nama atau @username'
                    : 'Cari tempat atau kota',
                fillColor: pale,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                prefixIcon: const Padding(
                  padding: EdgeInsets.all(10),
                  child: SpotIcon(Glyph.search, size: 18, accent: yellow),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundButton(
            glyph: Glyph.face,
            label: 'Profil',
            accent: grape,
            onTap: () => chooseTab(5),
          ),
        ],
      ),
    ],
  );

  Widget _greeting(bool wide) {
    final hour = DateTime.now().hour;
    final hello = hour < 11
        ? 'Pagi'
        : hour < 15
        ? 'Siang'
        : hour < 19
        ? 'Sore'
        : 'Malam';
    final name = repo.userId == null ? 'kamu' : repo.displayName;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, wide ? 10 : 6, 20, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$hello, $name!',
            style: small.copyWith(
              fontSize: wide ? 14 : 13,
              color: mutedOf(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Mau ke mana hari ini?',
            style: display(
              wide ? 30 : 26,
              color: inkOf(context),
              height: 1.08,
            ),
          ),
        ],
      ),
    );
  }

  Widget _exploreHeader(bool wide) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (!wide) ...[
              GlassButton(
                glyph: Glyph.back,
                label: 'Kembali',
                onTap: () => chooseTab(0),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Jelajah', style: display(34, color: inkOf(context))),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _RoundButton(
              glyph: Glyph.face,
              label: 'Profil',
              accent: grape,
              onTap: () => chooseTab(5),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {
            if (exploreMode == 0) refresh();
          },
          onChanged: (_) {
            if (exploreMode != 0) return;
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 450), refresh);
          },
          style: TextStyle(fontWeight: FontWeight.w800, color: inkOf(context)),
          decoration: InputDecoration(
            hintText: exploreMode == 1
                ? 'Cari nama atau @username'
                : 'Cari tempat atau kota',
            fillColor: cardOf(context),
            prefixIcon: const Padding(
              padding: EdgeInsets.all(13),
              child: SpotIcon(Glyph.search, size: 22, accent: yellow),
            ),
            suffixIcon: ListenableBuilder(
              listenable: search,
              builder: (context, _) => search.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'Hapus',
                      onPressed: () {
                        search.clear();
                        if (exploreMode == 0) refresh();
                      },
                      icon: const SpotIcon(
                        Glyph.close,
                        size: 18,
                        tint: false,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        FrostedSurface(
          radius: 18,
          fill: cardOf(context),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final (i, label) in [(0, 'Tempat'), (1, 'Teman')])
                Expanded(
                  child: Semantics(
                    selected: exploreMode == i,
                    button: true,
                    child: Bouncy(
                      scale: .98,
                      onTap: () {
                        if (exploreMode == i) return;
                        setState(() => exploreMode = i);
                        if (i == 0) refresh();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: exploreMode == i ? ink : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                            color: exploreMode == i ? Colors.white : muted,
                          ),
                        ),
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

  // ---------- Peta ----------

  void _focusMapGroup(MapPlaceGroup group, {bool cycle = false}) {
    final active = group.isActive(focused);
    if (active && cycle && group.indices.length == 1) {
      setState(() => focused = -1);
      return;
    }
    final nextIdx = cycle && active && group.indices.length > 1
        ? group.indices[
              (group.indices.indexOf(focused) + 1) % group.indices.length]
        : group.indices.first;
    final wasHidden = focused < 0;
    setState(() => focused = nextIdx);
    if (wasHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && carousel.hasClients) carousel.jumpToPage(nextIdx);
      });
    } else if (carousel.hasClients) {
      carousel.animateToPage(
        nextIdx,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _map(bool wide) {
    final here = position == null
        ? null
        : LatLng(position!.latitude, position!.longitude);
    final hasSelection = spots.isNotEmpty && focused >= 0 && focused < spots.length;
    final bottomInset = wide ? 24.0 : 112.0;

    final CameraFit? overviewFit;
    final LatLng initialCenter;
    final double initialZoom;
    if (here != null && !farAway) {
      overviewFit = null;
      initialCenter = here;
      initialZoom = 12.0;
    } else if (spots.length > 1) {
      final pts = [for (final s in spots) LatLng(s.lat, s.lng)];
      overviewFit = CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(pts),
        padding: const EdgeInsets.all(56),
        maxZoom: 11.5,
      );
      initialCenter = pts.first;
      initialZoom = 11.5;
    } else if (spots.length == 1) {
      overviewFit = null;
      initialCenter = LatLng(spots.first.lat, spots.first.lng);
      initialZoom = 12.0;
    } else {
      overviewFit = null;
      initialCenter = const LatLng(-2.5, 117.5);
      initialZoom = 4.5;
    }

    return Stack(
      children: [
        FlutterMap(
          key: ValueKey('map-$farAway-${spots.isEmpty}'),
          mapController: mapController,
          options: MapOptions(
            initialCameraFit: overviewFit,
            initialCenter: initialCenter,
            initialZoom: initialZoom,
            backgroundColor: spotsMapCanvasColor,
            onTap: (_, _) {
              if (focused >= 0 ||
                  expandedClusterSpotId != null ||
                  mapFilterOpen) {
                setState(() {
                  focused = -1;
                  expandedClusterSpotId = null;
                  mapFilterOpen = false;
                });
              }
            },
            onPositionChanged: (camera, _) {
              if (expandedClusterSpotId != null &&
                  camera.zoom < kMapBundleMaxZoom) {
                setState(() => expandedClusterSpotId = null);
              }
            },
          ),
          children: [
            const SpotsMapTileLayer(),
            if (here != null)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: here,
                    radius: 20000,
                    useRadiusInMeter: true,
                    color: piko.withValues(alpha: .06),
                    borderColor: piko.withValues(alpha: .3),
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            if (here != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: here,
                    width: 60,
                    height: 60,
                    child: const _MeDot(),
                  ),
                ],
              ),
            SpotsClusterPinsLayer(
              spots: spots,
              mapController: mapController,
              repo: repo,
              pinSize: 44,
              focusedIndex: focused,
              expandedSpotId: expandedClusterSpotId,
              onExpandedChanged: (id) =>
                  setState(() => expandedClusterSpotId = id),
              onSelectGroup: (group, _) => _focusMapGroup(group),
              singleBuilder: (_, group, rep, active) => _MapPin(
                spot: rep,
                index: group.indices.first,
                active: active,
                onTap: () => _focusMapGroup(group, cycle: true),
              ),
            ),
            SpotsMapLabelsLayer(
              spots: spots,
              focusedIndex: focused,
              expandedSpotId: expandedClusterSpotId,
              userPoint: here,
              pinSize: 44,
              activeScale: 1.14,
              topInset: MediaQuery.paddingOf(context).top + 74,
              bottomInset: hasSelection ? bottomInset + 132 : bottomInset,
            ),
            const RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              attributions: [
                TextSourceAttribution('OpenStreetMap contributors · HOT'),
              ],
            ),
          ],
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 12,
          left: 16,
          right: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (!wide) ...[
                    GlassButton(
                      glyph: Glyph.back,
                      label: 'Kembali',
                      onTap: () => chooseTab(0),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _MapTypeFilterButton(
                        selected: category,
                        count: spots.length,
                        loading: loading,
                        expanded: mapFilterOpen,
                        onTap: () =>
                            setState(() => mapFilterOpen = !mapFilterOpen),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassButton(
                    glyph: Glyph.locate,
                    label: 'Lokasiku',
                    onTap: () {
                      if (here != null) mapController.move(here, 13);
                      locate();
                    },
                  ),
                ],
              ),
              if (mapFilterOpen)
                Padding(
                  padding: EdgeInsets.only(left: wide ? 0 : 54, top: 8),
                  child: _MapTypeDropdownList(
                    selected: category,
                    onPick: (picked) {
                      setState(() => mapFilterOpen = false);
                      chooseCategory(picked);
                    },
                  ),
                ),
            ],
          ),
        ),
        if (error != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 80,
            left: 0,
            right: 0,
            child: Notice(error!, onRetry: refresh),
          ),
        if (hasSelection)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            height: 124,
            child: PageView.builder(
              controller: carousel,
              itemCount: spots.length,
              onPageChanged: (i) {
                setState(() => focused = i);
                mapController.move(
                  LatLng(spots[i].lat, spots[i].lng),
                  math.max(mapController.camera.zoom, kMapBundleMaxZoom + 0.5),
                );
              },
              itemBuilder: (context, i) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Stack(
                      children: [
                        _MiniCard(
                          spot: spots[i],
                          repo: repo,
                          onTap: () => open(spots[i]),
                          onRoute: () => openRoute(context, spots[i]),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Semantics(
                            button: true,
                            label: 'Tutup pilihan spot',
                            child: Bouncy(
                              scale: .9,
                              onTap: () => setState(() => focused = -1),
                              child: Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: pale,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: line),
                                ),
                                child: const SpotIcon(
                                  Glyph.close,
                                  size: 13,
                                  color: ink,
                                  tint: false,
                                ),
                              ),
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
      ],
    );
  }

  // ---------- Profil ----------

  Widget _profile(bool wide) {
    final me = repo.userId;
    if (me == null) {
      final top = MediaQuery.paddingOf(context).top;
      return Stack(
        children: [
          Center(
            child: EmptyState(
              title: 'Masuk dulu,\nbiar spotmu awet.',
              action: 'Masuk / Daftar',
              mood: PikoMood.wink,
              kind: MascotKind.piko,
              onAction: () => openAuth(context, repo),
            ),
          ),
          Positioned(
            top: top + 12,
            right: 16,
            child: GlassButton(
              glyph: Glyph.settings,
              label: 'Pengaturan',
              onTap: () => openSettings(context, repo),
            ),
          ),
        ],
      );
    }
    return ProfilePage(
      key: ValueKey('profile-$me'),
      repo: repo,
      userId: me,
      embedded: true,
      refreshTick: _navRefreshSeq,
      onCreate: create,
      onSignOut: () async {
        await repo.signOut();
        if (mounted) refresh();
      },
      extras: [
        StoreEntryCard(
          key: ValueKey(me),
          repo: repo,
          start: position == null
              ? null
              : LatLng(position!.latitude, position!.longitude),
        ),
        _InviteCard(onTap: () => shareInvite(context, repo)),
      ],
    );
  }
}

// ---------- Komponen kecil ----------

/// Maskot interaktif pengganti tombol refresh di bagian "Dekat kamu".
class _DekatMascot extends StatefulWidget {
  const _DekatMascot();
  @override
  State<_DekatMascot> createState() => _DekatMascotState();
}

class _DekatMascotState extends State<_DekatMascot> {
  static const _notes = [
    'Ketuk aku!',
    'Lagi ngecek sekitar…',
    'Ada spot seru!',
    'Yuk jelajah!',
  ];
  int _tapCount = 0;
  bool _showTip = false;
  Timer? _hideTip;

  @override
  void dispose() {
    _hideTip?.cancel();
    super.dispose();
  }

  void _onTap() {
    HapticFeedback.lightImpact();
    _hideTip?.cancel();
    setState(() {
      _tapCount++;
      _showTip = true;
    });
    _hideTip = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _showTip = false);
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Piko maskot',
    child: Bouncy(
      scale: .9,
      onTap: _onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showTip)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: cardOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: lineOf(context)),
                boxShadow: surfaceShadow,
              ),
              child: Text(
                _notes[_tapCount % _notes.length],
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  color: inkOf(context),
                ),
              ),
            ),
          AnimatedRotation(
            turns: calm(context) ? 0 : (_tapCount % 2 == 1 ? .06 : 0),
            duration: motionTime(context, motionPage),
            curve: Curves.elasticOut,
            child: const Piko(size: 38, mood: PikoMood.happy, wave: true),
          ),
        ],
      ),
    ),
  );
}

/// Tombol Peta & jumlah destinasi yang dapat ditekan untuk memilih tipe spot.
/// Warnanya otomatis mengikuti warna tipe spot yang sedang dipilih.
class _MapTypeFilterButton extends StatelessWidget {
  const _MapTypeFilterButton({
    required this.selected,
    required this.count,
    required this.loading,
    required this.expanded,
    required this.onTap,
  });

  final String? selected;
  final int count;
  final bool loading, expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeCat = selected == null ? null : categoryOf(selected!);
    final bg = activeCat?.color ?? cardOf(context);
    final fg = activeCat == null ? inkOf(context) : foregroundOn(bg);
    final badgeBg = activeCat == null ? mint : fg.withValues(alpha: .18);
    final badgeFg = activeCat == null ? Colors.white : fg;

    return Semantics(
      button: true,
      expanded: expanded,
      label: 'Filter tipe spot peta',
      child: Bouncy(
        scale: .97,
        onTap: onTap,
        child: AnimatedContainer(
          duration: motionTime(context, motionQuick),
          curve: easyEaseCurve,
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: activeCat == null ? lineOf(context) : fg.withValues(alpha: .28),
              width: 1.4,
            ),
            boxShadow: surfaceShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpotIcon(
                activeCat?.glyph ?? Glyph.map,
                size: 19,
                color: fg,
                accent: activeCat == null ? mint : fg,
                tint: activeCat == null,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  activeCat?.label ?? 'Peta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  loading ? '…' : '$count',
                  style: TextStyle(
                    color: badgeFg,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: expanded ? .5 : 0,
                duration: motionTime(context, motionQuick),
                child: SpotIcon(
                  Glyph.chevronDown,
                  size: 16,
                  color: fg,
                  tint: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapTypeDropdownList extends StatelessWidget {
  const _MapTypeDropdownList({required this.selected, required this.onPick});
  final String? selected;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final items = [allCategory, ...spotCategories];
    final dark = isDark(context);
    return FrostedSurface(
      radius: 20,
      sigma: 16,
      fill: cardOf(context).withValues(alpha: dark ? .82 : .90),
      borderColor: (dark ? Colors.white : lineOf(context)).withValues(
        alpha: dark ? .14 : .9,
      ),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 172, maxHeight: 340),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final cat in items)
                  _MapTypeDropdownItem(
                    cat: cat,
                    active: selected == cat.key,
                    onTap: () => onPick(cat.key),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapTypeDropdownItem extends StatelessWidget {
  const _MapTypeDropdownItem({
    required this.cat,
    required this.active,
    required this.onTap,
  });
  final SpotCategory cat;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final fg = active ? foregroundOn(cat.color) : inkOf(context);
    final iconColor = active
        ? fg
        : dark
        ? Color.lerp(cat.color, Colors.white, .25)!
        : edgeOf(cat.color);
    return Semantics(
      selected: active,
      button: true,
      label: cat.label,
      child: Bouncy(
        scale: .97,
        onTap: onTap,
        child: AnimatedContainer(
          duration: motionTime(context, motionQuick),
          curve: easyEaseCurve,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active ? cat.color : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              SpotIcon(
                cat.glyph,
                size: 18,
                color: iconColor,
                accent: cat.color,
                tint: !active,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  cat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    color: fg,
                  ),
                ),
              ),
              if (active) ...[
                const SizedBox(width: 4),
                SpotIcon(Glyph.check, size: 14, color: fg, tint: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Twinkle extends StatefulWidget {
  const _Twinkle({required this.size, required this.color}) : delay = 0;
  final double size, delay;
  final Color color;
  @override
  State<_Twinkle> createState() => _TwinkleState();
}

class _TwinkleState extends State<_Twinkle>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final t = (controller.value + widget.delay) % 1;
      final s = .7 + math.sin(t * math.pi * 2) * .3;
      return Transform.rotate(
        angle: t * math.pi / 2,
        child: Transform.scale(
          scale: calm(context) ? 1 : s,
          child: SpotIcon(
            Glyph.sparkle,
            size: widget.size,
            color: widget.color,
            accent: widget.color,
          ),
        ),
      );
    },
  );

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
}

class _FloatingNav extends StatelessWidget {
  const _FloatingNav({
    required this.tab,
    required this.onTab,
    required this.onCreate,
    this.dark = false,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onCreate;
  final bool dark;

  // Beranda (0), Peta (2) | + | Reels (3), Market (4). Profil berada di kanan atas.
  static const left = [0, 2], right = [3, 4];

  bool active(int index) => index == 0 ? (tab == 0 || tab == 1) : tab == index;

  @override
  Widget build(BuildContext context) {
    final useDark = dark || isDark(context);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(22, 0, 22, 10),
      child: FrostedSurface(
        radius: 24,
        sigma: 22,
        dark: useDark,
        fill: (useDark ? darkGlassFill : Colors.white).withValues(
          alpha: useDark ? .64 : .72,
        ),
        borderColor: Colors.white.withValues(alpha: useDark ? .14 : .78),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: useDark ? .34 : .12),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
        child: SizedBox(
          height: 54,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                for (final i in left)
                  Expanded(
                    child: _NavItem(
                      item: _tabs[i],
                      active: active(i),
                      dark: useDark,
                      onTap: () => onTab(i),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Tooltip(
                    message: 'Bagikan spot',
                    child: Chunky(
                      onTap: onCreate,
                      color: piko,
                      radius: 15,
                      depth: 2,
                      label: 'Bagikan spot',
                      padding: const EdgeInsets.all(9),
                      child: const SpotIcon(
                        Glyph.plus,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                for (final i in right)
                  Expanded(
                    child: _NavItem(
                      item: _tabs[i],
                      active: active(i),
                      dark: useDark,
                      onTap: () => onTab(i),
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

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.item,
    required this.active,
    required this.onTap,
    this.dark = false,
  });
  final _Tab item;
  final bool active, dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final idle = dark ? darkMuted : muted;
    final on = dark ? Colors.white : piko;
    return Semantics(
      selected: active,
      button: true,
      label: item.label,
      child: Tooltip(
        message: item.label,
        child: Bouncy(
          onTap: onTap,
          scale: .91,
          child: AnimatedContainer(
            duration: motionTime(context, motionPage),
            curve: easyEaseCurve,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active
                  ? (dark
                        ? Colors.white.withValues(alpha: .16)
                        : pale.withValues(alpha: .88))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: active
                  ? Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: .20)
                          : line.withValues(alpha: .85),
                      width: 1.1,
                    )
                  : null,
            ),
            child: TweenAnimationBuilder<double>(
              key: ValueKey(active),
              tween: Tween(begin: active ? 0 : 1, end: 1),
              duration: motionTime(context, motionPage),
              curve: easyEaseCurve,
              builder: (_, v, child) => Transform.scale(
                scale: active ? .92 + v * .08 : 1,
                child: child,
              ),
              child: SpotIcon(
                item.glyph,
                size: 21,
                color: active ? on : idle,
                accent: item.color,
                tint: active,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.tab,
    required this.onTab,
    required this.onCreate,
    required this.repo,
  });
  final SpotsRepository repo;
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
        child: SizedBox(
          width: 248,
          child: FrostedSurface(
            radius: 30,
            sigma: 20,
            fill: cardOf(context).withValues(alpha: dark ? .72 : .80),
            borderColor: Colors.white.withValues(alpha: dark ? .14 : .78),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .30 : .09),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: dark
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    gradient: brandGradient,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const SpotIcon(
                                    Glyph.pin,
                                    size: 18,
                                    color: Colors.white,
                                    accent: yellow,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Text(
                                  'spots.',
                                  style: display(24, color: darkInk),
                                ),
                              ],
                            )
                          : SvgPicture.asset('assets/logo.svg', height: 34),
                    ),
                  ),
                ),
                Divider(height: 1, color: lineOf(context)),
                const SizedBox(height: 12),
                for (final item in _tabs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Semantics(
                      selected: tab == item.index,
                      button: true,
                      child: Bouncy(
                        scale: .97,
                        onTap: () => onTab(item.index),
                        child: AnimatedContainer(
                          duration: motionTime(context, motionPage),
                          curve: easyEaseCurve,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            gradient: tab == item.index
                                ? const LinearGradient(
                                    colors: [
                                      Color(0xFF62A2FF),
                                      Color(0xFF3B76F6),
                                    ],
                                  )
                                : null,
                            color: tab == item.index
                                ? piko
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: tab == item.index
                                ? const [
                                    BoxShadow(
                                      color: Color(0x2B3B76F6),
                                      blurRadius: 12,
                                      offset: Offset(0, 5),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            children: [
                              SpotIcon(
                                item.glyph,
                                size: 22,
                                color: tab == item.index
                                    ? Colors.white
                                    : mutedOf(context),
                                accent: piko,
                                tint: false,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                item.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: tab == item.index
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
                const SizedBox(height: 12),
                Chunky(
                  onTap: onCreate,
                  color: piko,
                  radius: 99,
                  expand: true,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpotIcon(
                        Glyph.plus,
                        size: 20,
                        color: Colors.white,
                        tint: false,
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Bagikan spot',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: lineOf(context)),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(child: RailExtras(repo: repo)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.glyph,
    required this.label,
    required this.accent,
    required this.onTap,
  });
  final Glyph glyph;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: Bouncy(
        onTap: onTap,
        scale: .91,
        child: FrostedSurface(
          radius: 99,
          sigma: 16,
          fill: cardOf(context).withValues(alpha: .88),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: SpotIcon(
                glyph,
                size: 20,
                color: inkOf(context),
                accent: piko,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MeDot extends StatefulWidget {
  const _MeDot();
  @override
  State<_MeDot> createState() => _MeDotState();
}

class _MeDotState extends State<_MeDot> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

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

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 18 + controller.value * 40,
          height: 18 + controller.value * 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: piko.withValues(alpha: (1 - controller.value) * .35),
          ),
        ),
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: piko,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: const [
              BoxShadow(color: Color(0x55192553), blurRadius: 8),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MapPin extends StatefulWidget {
  const _MapPin({
    required this.spot,
    required this.index,
    required this.active,
    required this.onTap,
  });
  final Spot spot;
  final int index;
  final bool active;
  final VoidCallback onTap;
  @override
  State<_MapPin> createState() => _MapPinState();
}

class _MapPinState extends State<_MapPin> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: motionReveal,
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 30 * math.min(widget.index, 4)), () {
      if (mounted) controller.forward();
    });
  }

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
  Widget build(BuildContext context) {
    final category = categoryOf(widget.spot.category);
    return Semantics(
      button: true,
      label: widget.spot.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, child) => Transform.scale(
            alignment: Alignment.bottomCenter,
            scale:
                (.86 + motionCurve.transform(controller.value) * .14) *
                (widget.active ? 1.14 : 1),
            child: child,
          ),
          child: SpotsMapPin(
            categoryKey: widget.spot.category,
            color: category.color,
            size: 44,
            active: widget.active,
          ),
        ),
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.spot,
    required this.repo,
    required this.onTap,
    required this.onRoute,
  });
  final Spot spot;
  final SpotsRepository repo;
  final VoidCallback onTap, onRoute;

  @override
  Widget build(BuildContext context) => Bouncy(
    scale: .97,
    onTap: onTap,
    child: FrostedSurface(
      radius: 26,
      fill: cardOf(context),
      padding: const EdgeInsets.all(8),
      shadows: [
        BoxShadow(
          color: ink.withValues(alpha: .16),
          blurRadius: 22,
          offset: const Offset(0, 8),
        ),
      ],
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: SizedBox.square(
              dimension: 92,
              child: AbsorbPointer(
                child: SpotGallery(
                  media: spot.media.take(1).toList(),
                  repo: repo,
                  height: 92,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spot.title,
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.1
                      ? 1
                      : 2,
                  overflow: TextOverflow.ellipsis,
                  style: title.copyWith(fontSize: 16, color: inkOf(context)),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    spot.city,
                    if (spot.distanceKm != null)
                      distanceLabel(spot.distanceKm!),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small.copyWith(color: mutedOf(context)),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpotIcon(
                        Glyph.heart,
                        size: 16,
                        color: isDark(context)
                            ? coral
                            : const Color(0xFFB8455A),
                        accent: coral,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        compact(spot.likes),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: inkOf(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const SpotIcon(
                        Glyph.chat,
                        size: 16,
                        color: piko,
                        accent: piko,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        compact(spot.comments),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: inkOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Bouncy(
            onTap: onRoute,
            child: Container(
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF62A2FF), Color(0xFF3B76F6)],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .36),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x283B76F6),
                    blurRadius: 12,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpotIcon(
                    Glyph.route,
                    size: 20,
                    color: Colors.white,
                    tint: false,
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Rute',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    ),
  );
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Bouncy(
      scale: .97,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: dark
                ? const [Color(0xFF282542), Color(0xFF352336)]
                : const [Color(0xFFFFF1C7), Color(0xFFFFE0E6)],
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: dark ? darkGlassBorder : const Color(0xFFFFD98A),
            width: 2,
          ),
        ),
        child: Row(
          children: [
            const MascotCrew(
              kinds: [MascotKind.mimi, MascotKind.piko, MascotKind.jojo],
              size: 38,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ajak squad-mu',
                    style: title.copyWith(fontSize: 16, color: inkOf(context)),
                  ),
                  Text(
                    'Kirim kartu undangan ke teman',
                    style: small.copyWith(
                      fontSize: 12.5,
                      color: mutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: dark ? piko : ink,
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Text(
                'Ajak',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
