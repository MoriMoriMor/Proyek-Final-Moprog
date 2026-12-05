import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spots/demo_repository.dart';
import 'package:spots/reels.dart';
import 'package:spots/spot_views.dart';
import 'package:spots/spots_app.dart';
import 'package:spots/ui/piko.dart';
import 'package:spots/ui/spot_icons.dart';
import 'package:spots/ui/theme.dart';
import 'package:spots/ui/widgets.dart';

void main() {
  testWidgets('beranda minimal tanpa logo, level, viral/stories ganda, dan punya 1 cara ke peta', (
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

    // Tidak ada logo SVG asset (assets/logo.svg), teks buka peta ganda, card viral/market ganda, atau quest/level di beranda.
    expect(
      find.byWidgetPredicate(
        (w) => w is SvgPicture && w.bytesLoader is SvgAssetLoader,
      ),
      findsNothing,
    );
    expect(find.byType(SpotsLogoLoader), findsNothing);
    expect(find.text('Buka peta sekitar'), findsNothing);
    expect(find.text('Lagi viral'), findsNothing);
    expect(find.text('Bisa dipesan'), findsNothing);
    expect(find.textContaining('Level '), findsNothing);
    // Hanya 1 maskot interaktif langka sebagai pengganti tombol refresh "Dekat kamu".
    expect(find.byType(Piko), findsOneWidget);
    expect(find.bySemanticsLabel('Peta'), findsOneWidget);
    expect(find.bySemanticsLabel('Cari teman'), findsNothing);

    // Cari & teman tergabung dalam halaman Jelajah (Tempat | Teman).
    await tester.tap(find.text('Cari tempat atau teman…'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Jelajah'), findsOneWidget);
    expect(find.text('Tempat'), findsOneWidget);
    expect(find.text('Teman'), findsOneWidget);

    await tester.tap(find.text('Teman'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Saran teman'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('reels bebas maskot, label kategori, dan rating', (tester) async {
    final repo = DemoSpotsRepository();
    final spots = (await tester.runAsync(() => repo.feed(mode: 'popular')))!;

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ReelsView(
            spots: spots.take(3).toList(),
            repo: repo,
            onChanged: () {},
            onOpenStore: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(Mascot), findsNothing);
    expect(find.byType(CategorySticker), findsNothing);
    expect(find.text('Kuliner'), findsNothing);
    expect(find.text('Menginap'), findsNothing);
    expect(find.text('Wisata'), findsNothing);
    expect(find.textContaining('/5'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('detail spot tidak menampilkan bintang ulasan', (tester) async {
    final repo = DemoSpotsRepository();
    final spots = (await tester.runAsync(() => repo.feed(mode: 'popular')))!;

    await tester.pumpWidget(
      MaterialApp(
        theme: spotsTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SpotDetail(
            spot: spots.first,
            repo: repo,
            onChanged: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Kasih bintang'), findsNothing);
    final starIcons = tester
        .widgetList<SpotIcon>(find.byType(SpotIcon))
        .where((w) => w.glyph == Glyph.star);
    expect(starIcons, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
