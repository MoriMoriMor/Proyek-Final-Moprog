import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spots/create_spot_screen.dart';
import 'package:spots/demo_repository.dart';
import 'package:spots/game.dart';
import 'package:spots/market_screens.dart';
import 'package:spots/place_page.dart';
import 'package:spots/profile_page.dart';
import 'package:spots/reels.dart';
import 'package:spots/seller_screens.dart';
import 'package:spots/settings_page.dart';
import 'package:spots/spot_views.dart';
import 'package:spots/spots_app.dart';
import 'package:spots/ui/earth_globe.dart';
import 'package:spots/ui/preferences.dart';
import 'package:spots/ui/spot_icons.dart';
import 'package:spots/ui/theme.dart';
import 'package:spots/ui/widgets.dart';

void main() {
  test('tamu tidak punya sistem level, sedangkan akun terdaftar punya', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final repo = DemoSpotsRepository();
    GameState.instance.bind(repo);
    await GameState.instance.load();

    // Saat tamu (belum masuk), XP dan streak tetap 0 dan aksi tidak menambah XP.
    expect(GameState.instance.signedIn, isFalse);
    GameState.instance.track('post');
    expect(GameState.instance.xp, 0);
    expect(GameState.instance.streak, 0);

    // Setelah masuk akun, level/XP aktif.
    await repo.signIn('rara@spots.local', 'rahasia1');
    GameState.instance.bind(repo);
    await GameState.instance.load();
    expect(GameState.instance.signedIn, isTrue);
    final before = GameState.instance.xp;
    GameState.instance.track('like');
    expect(GameState.instance.xp, greaterThan(before));
  });

  test('akun biasa bukan admin, sedangkan admin@spots.id bisa ACC toko', () async {
    final repo = DemoSpotsRepository();
    await repo.signIn('rara@spots.local', 'rahasia1');
    expect(await repo.isAdmin(), isFalse);

    await repo.signIn('admin@spots.id', 'admin123');
    expect(await repo.isAdmin(), isTrue);

    await repo.signIn('admin@spots.app', 'admin123');
    expect(await repo.isAdmin(), isTrue);

    final pending = await repo.pendingApplications();
    expect(pending, isNotEmpty);
    final target = pending.first;
    await repo.reviewApplication(target.id, true);
    final after = await repo.pendingApplications();
    expect(after.any((a) => a.id == target.id), isFalse);
  });

  test('komentar mendukung balas komentar (parentId & replyToUsername)', () async {
    final repo = DemoSpotsRepository();
    await repo.signIn('bimo@spots.local', 'rahasia1');
    final initial = await repo.comments('d1');
    expect(initial.any((c) => c.parentId != null), isTrue);

    final parent = initial.last;
    await repo.addComment(
      'd1',
      'Siap meluncur pagi ini!',
      parentId: parent.id,
      replyToUsername: parent.username,
    );
    final updated = await repo.comments('d1');
    final reply = updated.first;
    expect(reply.parentId, parent.id);
    expect(reply.replyToUsername, parent.username);
    expect(reply.body, 'Siap meluncur pagi ini!');

    // Like & unlike komentar.
    await repo.setCommentLike(reply.id, true);
    var afterLike = await repo.comments('d1');
    expect(afterLike.first.liked, isTrue);
    expect(afterLike.first.likes, 1);

    await repo.setCommentLike(reply.id, false);
    afterLike = await repo.comments('d1');
    expect(afterLike.first.liked, isFalse);
    expect(afterLike.first.likes, 0);

    // Blokir pengguna dan kelola daftar blokir.
    await repo.setBlocked('u-Rara', true);
    final blocked = await repo.blockedUsers();
    expect(blocked.any((u) => u.id == 'u-Rara'), isTrue);
    await repo.setBlocked('u-Rara', false);
    expect((await repo.blockedUsers()).any((u) => u.id == 'u-Rara'), isFalse);
  });

  testWidgets('nav bar slim hanya ikon, profil kanan atas, kategori expandable & filter peta', (
    tester,
  ) async {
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

    // Bottom nav tanpa label teks (hanya ikon dengan semantics/tooltip).
    expect(find.text('Market'), findsNothing);
    expect(find.bySemanticsLabel('Peta'), findsOneWidget);
    expect(find.bySemanticsLabel('Reels'), findsOneWidget);
    expect(find.bySemanticsLabel('Market'), findsOneWidget);
    expect(find.bySemanticsLabel('Profil'), findsOneWidget);

    // Kategori beranda: awal hanya ikon, teks "Kuliner" di bar belum muncul sampai ditekan.
    expect(find.byType(ExpandableCategoryBar), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ExpandableCategoryBar),
        matching: find.text('Kuliner'),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Kuliner').first);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(
      find.descendant(
        of: find.byType(ExpandableCategoryBar),
        matching: find.text('Kuliner'),
      ),
      findsOneWidget,
    );

    // Buka tab Peta dari nav bar & buka dropdown filter tipe spot.
    await tester.tap(find.bySemanticsLabel('Peta').first);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.bySemanticsLabel('Filter tipe spot peta'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Filter tipe spot peta'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Nongkrong'), findsOneWidget);

    await tester.tap(find.text('Kuliner').last);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Kuliner'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('profil bersih tanpa ikon like di grid, tab ikon-saja & ada settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final repo = DemoSpotsRepository();
    await tester.runAsync(() => repo.signIn('rara@spots.local', 'rahasia1'));

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ProfilePage(repo: repo, userId: 'u-Rara'),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.bySemanticsLabel('Pengaturan'), findsOneWidget);
    expect(find.text('Simpanan'), findsNothing);
    expect(find.text('Pesanan'), findsNothing);

    // Grid postingan di profil tidak menampilkan ikon heart/like sebelum dibuka.
    final heartIcons = tester
        .widgetList<SpotIcon>(find.byType(SpotIcon))
        .where((w) => w.glyph == Glyph.heart);
    expect(heartIcons, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('detail spot metrik 1-baris, tempat bebas ranking, reels tanpa judul & support settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final repo = DemoSpotsRepository();
    final spots = (await tester.runAsync(() => repo.feed(mode: 'popular')))!;
    final spot = spots.firstWhere((s) => s.id == 'd1');

    // 1. SpotDetail: bebas kotak redundan 'suka'/'komentar', ada tombol Balas teks-saja & Suka komentar.
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SpotDetail(spot: spot, repo: repo, onChanged: () {}),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final verticalScroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.drag(verticalScroll, const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining(' suka'), findsNothing);
    expect(find.textContaining(' komentar'), findsNothing);

    await tester.drag(verticalScroll, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Obrolan'), findsOneWidget);
    expect(find.text('Balas'), findsWidgets);
    expect(find.bySemanticsLabel('Suka komentar'), findsWidgets);
    // Tidak ada lagi ikon reply di sebelah tulisan "Balas".
    final replyGlyphs = tester
        .widgetList<SpotIcon>(find.byType(SpotIcon))
        .where((w) => w.glyph == Glyph.reply);
    expect(replyGlyphs, isEmpty);

    // 2. PlacePage: tanpa badge ranking #1/#2 dan punya obrolan tempat.
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: PlacePage(
            repo: repo,
            from: spot,
            initial: [spot, spots[1]],
            onChanged: () {},
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('#1'), findsNothing);
    await tester.drag(
      find.byType(ListView).first,
      const Offset(0, -700),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Obrolan tempat'), findsOneWidget);

    // 3. ReelsView: tanpa tulisan "Reels", tanpa teks Simpan/Bagikan/Rute di ikon kanan, dan indikator reel terakhir.
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ReelsView(
            spots: [spots.first],
            repo: repo,
            onChanged: () {},
            onOpenStore: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Reels'), findsNothing);
    expect(find.text('Simpan'), findsNothing);
    expect(find.text('Bagikan'), findsNothing);
    expect(find.text('Rute'), findsNothing);
    expect(find.text('Sudah di reels paling akhir'), findsOneWidget);

    // 4. SettingsPage renders Mode gelap & Daftar blokir when signed in.
    await tester.runAsync(() => repo.signIn('rara@spots.local', 'rahasia1'));
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SettingsPage(repo: repo),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('Mode gelap'), findsOneWidget);
    expect(find.text('Mode ringkas'), findsNothing);
    expect(find.text('Admin Toko'), findsNothing);
    expect(find.text('Masuk akun Admin (Demo)'), findsNothing);
    expect(find.text('Daftar blokir'), findsOneWidget);
    expect(find.text('Kurangi animasi'), findsOneWidget);

    await tester.tap(find.text('Mode gelap'));
    await tester.pump();
    expect(AppPreferences.instance.darkMode, isTrue);

    // Pastikan ReelsView merespons refreshTick dengan kembali ke reel awal & memanggil onChanged.
    var reelRefreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        darkTheme: spotsDarkTheme(),
        themeMode: ThemeMode.dark,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ReelsView(
            spots: spots,
            repo: repo,
            refreshTick: 1,
            onChanged: () => reelRefreshes++,
            onOpenStore: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final pageView = tester.widget<PageView>(find.byType(PageView));
    pageView.controller?.jumpToPage(1);
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        darkTheme: spotsDarkTheme(),
        themeMode: ThemeMode.dark,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ReelsView(
            spots: spots,
            repo: repo,
            refreshTick: 2,
            onChanged: () => reelRefreshes++,
            onOpenStore: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(reelRefreshes, 1);
    expect(pageView.controller?.page?.round(), 0);

    await AppPreferences.instance.setDarkMode(false);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('adaptive loader: <1s skeleton, 1-3s logo, >=4s progress & teks pengisi', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SpotsAdaptiveLoader(
            loading: true,
            skeleton: Text('SKELETON_LAZY'),
            child: Text('LOADED'),
          ),
        ),
      ),
    );

    // < 1 detik: hanya skeleton lazy load, tanpa SpotsLogoLoader.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('SKELETON_LAZY'), findsOneWidget);
    expect(find.byType(SpotsLogoLoader), findsNothing);

    // 1 - 3 detik: tampilkan SpotsLogoLoader.
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(SpotsLogoLoader), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // >= 4 detik: tampilkan loading bar dan teks pengisi.
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SpotsLogoLoader), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Menyiapkan spot di sekitarmu…'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('globe pins >= 30, concentric radius math, & video duration limit 60s', () {
    expect(kGlobeSpots.length, greaterThanOrEqualTo(30));
    expect(innerRadius(radiusCard, 8), 16.0);
    expect(innerRadius(radiusControl, 4), 10.0);
    expect(innerRadius(12, 14), radiusBadge);
    expect(maxVideoDuration, const Duration(seconds: 60));
  });

  testWidgets('store showcase hides cart/promo & shows products sold by store', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final repo = DemoSpotsRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(body: MarketTab(repo: repo)),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.text('Etalase Toko'), findsOneWidget);
    expect(find.text('Lagi laris'), findsNothing);
    expect(find.textContaining('Jajan dari'), findsNothing);
    expect(find.byType(CartButton), findsNothing);
    expect(find.textContaining('barang dijual'), findsWidgets);

    final stores = (await tester.runAsync(() => repo.stores()))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: StorePage(repo: repo, storeId: stores.first.id, initial: stores.first),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Barang yang dijual'), findsOneWidget);
    expect(find.text('Lihat keranjang'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('admin review enforces 3 security audit checks before approval', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final repo = DemoSpotsRepository();
    await tester.runAsync(() => repo.signIn('admin@spots.id', 'admin123'));

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: AdminReviewPage(repo: repo),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.text('Audit & ACC toko'), findsOneWidget);
    expect(find.textContaining('Berkas '), findsWidgets);
    expect(find.text('Lengkapi 3 audit dulu'), findsWidgets);

    await tester.drag(
      find.byType(ListView).first,
      const Offset(0, -260),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final boxes = find.byType(CheckboxListTile);
    expect(boxes, findsAtLeast(3));
    for (var i = 0; i < 3; i++) {
      await tester.tap(boxes.at(i));
      await tester.pump();
    }
    expect(find.text('Setujui & Buka Toko'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });
}
