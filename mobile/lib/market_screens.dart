import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game.dart';
import 'share.dart';
import 'market.dart';
import 'spot_views.dart';
import 'route_page.dart';
import 'spots_repository.dart';
import 'ui/motion.dart';
import 'ui/piko.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

/// Keranjang dipakai bersama oleh semua layar.
final cart = Cart();

const marketCategories = spotCategories;

SpotCategory marketCategoryOf(String key) => categoryOf(key);

class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.product, required this.repo});
  final Product product;
  final SpotsRepository repo;

  @override
  Widget build(BuildContext context) {
    final path = product.imagePath;
    if (path == null || path.isEmpty) {
      return ColoredBox(
        color: const Color(0xFFFFF4D6),
        child: Center(
          child: SpotIcon(
            Glyph.bag,
            size: 44,
            accent: marketCategoryOf('lainnya').color,
          ),
        ),
      );
    }
    if (path.startsWith('demo:')) return DemoCover(seed: path);
    return SpotImage(
      url: repo.productImageUrl(path),
      fallback: const ColoredBox(color: pale),
    );
  }
}

class CartButton extends StatelessWidget {
  const CartButton({super.key, required this.repo, this.dark = false});
  final SpotsRepository repo;
  final bool dark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) => Semantics(
      button: true,
      label: 'Keranjang, ${cart.count} barang',
      child: Bouncy(
        onTap: () => openCart(context, repo),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dark
                    ? Colors.white.withValues(alpha: .85)
                    : cardOf(context),
                shape: BoxShape.circle,
                border: Border.all(color: lineOf(context)),
              ),
              child: const SpotIcon(Glyph.bag, size: 24, accent: yellow),
            ),
            if (cart.count > 0)
              Positioned(
                right: -4,
                top: -4,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(cart.count),
                  tween: Tween(begin: 1.6, end: 1),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.elasticOut,
                  builder: (_, s, child) =>
                      Transform.scale(scale: s, child: child),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: coral,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Text(
                      '${cart.count}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

// ---------- Tab Market ----------

class MarketTab extends StatefulWidget {
  const MarketTab({
    super.key,
    required this.repo,
    this.onOpenProfile,
    this.refreshTick = 0,
  });
  final SpotsRepository repo;
  final VoidCallback? onOpenProfile;
  final int refreshTick;
  @override
  State<MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends State<MarketTab> {
  final search = TextEditingController();
  final _scroll = ScrollController();
  String? category;
  List<Store> stores = [];
  Map<String, List<Product>> storeProducts = {};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant MarketTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      if (_scroll.hasClients) {
        if (calm(context)) {
          _scroll.jumpTo(0);
        } else {
          _scroll.animateTo(
            0,
            duration: motionPage,
            curve: easyEaseCurve,
          );
        }
      }
      load();
    }
  }

  @override
  void dispose() {
    search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        widget.repo.stores(query: search.text, category: category),
        widget.repo.activeStoreProducts(),
      ]);
      if (!mounted) return;
      setState(() {
        stores = results[0] as List<Store>;
        storeProducts = results[1] as Map<String, List<Product>>;
      });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _searchField() => TextField(
    controller: search,
    textInputAction: TextInputAction.search,
    onSubmitted: (_) => load(),
    style: TextStyle(fontWeight: FontWeight.w800, color: inkOf(context)),
    decoration: InputDecoration(
      hintText: 'Cari toko atau alamat',
      fillColor: cardOf(context),
      prefixIcon: const Padding(
        padding: EdgeInsets.all(13),
        child: SpotIcon(Glyph.search, size: 22, accent: yellow),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final storeSkeleton = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Shimmer(
        child: Column(
          children: List.generate(
            3,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Bone(height: 104, radius: 26),
            ),
          ),
        ),
      ),
    );
    return SpotsBackdrop(
      market: true,
      child: ScrollRevealShell(
        maxWidth: 1000,
        header: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: _searchField()),
                if (widget.onOpenProfile != null) ...[
                  const SizedBox(width: 8),
                  GlassButton(
                    glyph: Glyph.face,
                    label: 'Profil',
                    onTap: widget.onOpenProfile!,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            ExpandableCategoryBar(
              selected: category,
              padding: EdgeInsets.zero,
              onSelected: (value) {
                setState(() => category = value);
                load();
              },
            ),
          ],
        ),
        child: RefreshIndicator(
          color: piko,
          edgeOffset: top,
          onRefresh: load,
          child: CustomScrollView(
            key: const PageStorageKey('market-feed'),
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: top + 10),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Rise(
                                  child: Text(
                                    'Etalase Toko',
                                    style: display(34, color: inkOf(context)),
                                  ),
                                ),
                              ),
                              if (widget.onOpenProfile != null)
                                GlassButton(
                                  glyph: Glyph.face,
                                  label: 'Profil',
                                  onTap: widget.onOpenProfile!,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _searchField(),
                        ),
                        const SizedBox(height: 10),
                        ExpandableCategoryBar(
                          selected: category,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          onSelected: (value) {
                            setState(() => category = value);
                            load();
                          },
                        ),
                        SectionTitle(
                          'Barang dari toko',
                          trailing: loading
                              ? null
                              : Pill(
                                  color: surface2Of(context),
                                  child: Text(
                                    '${stores.length}',
                                    style: TextStyle(color: inkOf(context)),
                                  ),
                                ),
                        ),
                        if (error != null) Notice(error!, onRetry: load),
                      ],
                    ),
                  ),
                ),
              ),
              if (loading)
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: SpotsAdaptiveLoader(
                        loading: true,
                        skeleton: storeSkeleton,
                        child: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                )
              else if (stores.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    title: 'Belum ada toko\ndi sini.',
                    mood: PikoMood.wow,
                    kind: MascotKind.tote,
                  ),
                )
              else
                SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.crossAxisExtent >= 760 ? 2 : 1;
                    final contentWidth = constraints.crossAxisExtent > 1000
                        ? 1000.0
                        : constraints.crossAxisExtent;
                    final inset =
                        (constraints.crossAxisExtent - contentWidth) / 2 + 16;
                    final rows = (stores.length / columns).ceil();
                    return SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      sliver: SliverList.builder(
                        itemCount: rows,
                        itemBuilder: (context, row) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var col = 0; col < columns; col++) ...[
                                if (col > 0) const SizedBox(width: 12),
                                Expanded(
                                  child: row * columns + col >= stores.length
                                      ? const SizedBox()
                                      : Rise(
                                          index: row,
                                          child: StoreCard(
                                            store: stores[row * columns + col],
                                            repo: widget.repo,
                                            products:
                                                storeProducts[stores[row *
                                                                columns +
                                                            col]
                                                        .id] ??
                                                const [],
                                            onTap: () => openStore(
                                              context,
                                              widget.repo,
                                              stores[row * columns + col].id,
                                              initial:
                                                  stores[row * columns + col],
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
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 140)),
            ],
          ),
        ),
      ),
    );
  }
}

class StoreCard extends StatelessWidget {
  const StoreCard({
    super.key,
    required this.store,
    required this.onTap,
    this.compactWidth,
    this.products = const [],
    this.repo,
  });
  final Store store;
  final VoidCallback onTap;
  final double? compactWidth;
  final List<Product> products;
  final SpotsRepository? repo;

  @override
  Widget build(BuildContext context) {
    final category = marketCategoryOf(store.category);
    final showcase = products.take(4).toList();
    return Bouncy(
      scale: .97,
      onTap: onTap,
      child: Container(
        width: compactWidth,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardOf(context),
          borderRadius: BorderRadius.circular(radiusCard),
          border: Border.all(color: lineOf(context)),
          boxShadow: surfaceShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    innerRadius(radiusCard, 10),
                  ),
                  child: SizedBox.square(
                    dimension: 72,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            category.color.withValues(alpha: .20),
                            category.color.withValues(alpha: .46),
                          ],
                        ),
                      ),
                      child: Center(
                        child: Mascot(
                          kind: category.mascot,
                          size: 52,
                          bounce: false,
                          interactive: false,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: title.copyWith(
                          fontSize: 16,
                          color: inkOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        store.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small.copyWith(
                          fontSize: 12,
                          color: mutedOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _Badge(
                        showcase.isEmpty
                            ? category.label
                            : '${products.length} barang dijual',
                        category.color,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Transform.rotate(
                  angle: 3.1416,
                  child: SpotIcon(
                    Glyph.back,
                    size: 18,
                    color: mutedOf(context),
                    tint: false,
                  ),
                ),
              ],
            ),
            if (showcase.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: showcase.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final item = showcase[i];
                    return Container(
                      width: 168,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: surface2Of(context),
                        borderRadius: BorderRadius.circular(radiusControl),
                        border: Border.all(color: lineOf(context)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              innerRadius(radiusControl, 6),
                            ),
                            child: SizedBox.square(
                              dimension: 58,
                              child: repo != null
                                  ? ProductImage(product: item, repo: repo!)
                                  : DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: category.color.withValues(
                                          alpha: .16,
                                        ),
                                      ),
                                      child: Center(
                                        child: SpotIcon(
                                          Glyph.bag,
                                          size: 20,
                                          color: category.color,
                                          tint: false,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: inkOf(context),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  rupiah(item.price),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: coral,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: foregroundOn(color),
        fontWeight: FontWeight.w900,
        fontSize: 11.5,
      ),
    ),
  );
}

// ---------- Halaman toko ----------

Future<void> openStore(
  BuildContext context,
  SpotsRepository repo,
  String storeId, {
  Store? initial,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => StorePage(repo: repo, storeId: storeId, initial: initial),
  ),
);

class StorePage extends StatefulWidget {
  const StorePage({
    super.key,
    required this.repo,
    required this.storeId,
    this.initial,
  });
  final SpotsRepository repo;
  final String storeId;
  final Store? initial;
  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  late Store? store = widget.initial;
  List<Product> products = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        widget.repo.store(widget.storeId),
        widget.repo.products(widget.storeId),
      ]);
      if (!mounted) return;
      setState(() {
        store = results[0] as Store?;
        products = (results[1] as List<Product>)
            .where((p) => p.active)
            .toList();
      });
      if (cart.store?.id == widget.storeId) cart.refreshProducts(products);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _showProductDetail(Store shop, Product product) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: cardOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    innerRadius(radiusCard, 6),
                  ),
                  child: SizedBox.square(
                    dimension: 84,
                    child: ProductImage(product: product, repo: widget.repo),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: display(22, color: inkOf(context)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rupiah(product.price),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: coral,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.soldOut
                            ? 'Stok sedang kosong di ${shop.name}'
                            : 'Tersedia di ${shop.name}',
                        style: small.copyWith(
                          fontSize: 12,
                          color: mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (product.description.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                product.description,
                style: small.copyWith(color: inkOf(context), height: 1.45),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: inkOf(context),
                    side: BorderSide(color: lineOf(context)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radiusControl),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    openRouteTo(context, shop.name, shop.lat, shop.lng);
                  },
                  icon: const SpotIcon(Glyph.pin, size: 17, accent: coral),
                  label: const Text(
                    'Rute',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Chunky(
                    expand: true,
                    color: coral,
                    onTap: () {
                      final info = shop.contact.trim();
                      if (info.isNotEmpty) {
                        Clipboard.setData(ClipboardData(text: info));
                      }
                      Navigator.pop(context);
                      message(
                        this.context,
                        info.isEmpty
                            ? 'Kunjungi ${shop.name} langsung di ${shop.address}.'
                            : 'Kontak ${shop.name} ($info) disalin.',
                      );
                    },
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Text(
                      shop.contact.trim().isEmpty
                          ? 'Info toko'
                          : 'Salin kontak toko',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final shop = store;
    final top = MediaQuery.paddingOf(context).top;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Scaffold(
      backgroundColor: bgOf(context),
      body: shop == null
          ? Center(
              child: loading
                  ? const Piko(size: 110, mood: PikoMood.wow)
                  : EmptyState(
                      title: error ?? 'Toko tidak ditemukan.',
                      action: 'Kembali',
                      onAction: () => Navigator.pop(context),
                    ),
            )
          : ScrollRevealShell(
              maxWidth: 900,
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
                      shop.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: title.copyWith(
                        fontSize: 16,
                        color: inkOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _storeOverflow(shop),
                ],
              ),
              child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 100),
                  children: [
                    _header(shop, top),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (error != null) Notice(error!, onRetry: load),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Barang yang dijual',
                                      style: display(26, color: inkOf(context)),
                                    ),
                                  ),
                                  if (shop.contact.trim().isNotEmpty)
                                    TextButton(
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: shop.contact),
                                        );
                                        message(
                                          context,
                                          'Kontak toko disalin: ${shop.contact}',
                                        );
                                      },
                                      child: const Text(
                                        'Salin kontak',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (loading && products.isEmpty)
                                Shimmer(
                                  child: Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    children: List.generate(
                                      4,
                                      (_) => const SizedBox(
                                        width: 160,
                                        child: Bone(height: 220, radius: 24),
                                      ),
                                    ),
                                  ),
                                )
                              else if (products.isEmpty)
                                const EmptyState(
                                  title: 'Belum ada barang\nditampilkan.',
                                  mood: PikoMood.sleepy,
                                )
                              else
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: products.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: wide ? 4 : 2,
                                        mainAxisSpacing: 12,
                                        crossAxisSpacing: 12,
                                        mainAxisExtent: 252,
                                      ),
                                  itemBuilder: (context, i) => Rise(
                                    index: i,
                                    child: _ProductCard(
                                      product: products[i],
                                      repo: widget.repo,
                                      onTap: () => _showProductDetail(
                                        shop,
                                        products[i],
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
                ),
              ),
            ),
    );
  }

  Widget _storeOverflow(Store shop) => SpotsOverflowMenu<String>(
    size: 40,
    items: [
      const SpotsOverflowItem(
        value: 'route',
        label: 'Buka rute lokasi',
        glyph: Glyph.pin,
      ),
      const SpotsOverflowItem(
        value: 'share',
        label: 'Bagikan toko',
        glyph: Glyph.share,
      ),
    ],
    onSelected: (value) {
      if (value == 'route') {
        openRouteTo(context, shop.name, shop.lat, shop.lng);
      } else if (value == 'share') {
        shareStore(context, shop);
      }
    },
  );

  Widget _header(Store shop, double top) {
    final category = marketCategoryOf(shop.category);
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [category.color, Color.lerp(category.color, grape, .55)!],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlassButton(
                glyph: Glyph.back,
                label: 'Kembali',
                onTap: () => Navigator.maybePop(context),
              ),
              const Spacer(),
              _storeOverflow(shop),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Rise(child: CategorySticker(category)),
                    const SizedBox(height: 10),
                    Rise(
                      index: 1,
                      child: Text(
                        shop.name,
                        style: display(32, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      shop.address,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (shop.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        shop.description,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Rise(
                index: 2,
                child: Mascot(kind: category.mascot, size: 92, wave: true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Bouncy(
                onTap: () =>
                    openRouteTo(context, shop.name, shop.lat, shop.lng),
                child: _HeaderChip(Glyph.pin, 'Buka rute toko'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip(this.glyph, this.text);
  final Glyph glyph;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .22),
      borderRadius: BorderRadius.circular(radiusControl),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SpotIcon(glyph, size: 17, color: Colors.white, tint: false),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 12.5,
          ),
        ),
      ],
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.repo,
    required this.onTap,
  });
  final Product product;
  final SpotsRepository repo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Bouncy(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cardOf(context),
        borderRadius: BorderRadius.circular(radiusCard),
        border: Border.all(color: lineOf(context)),
        boxShadow: surfaceShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(innerRadius(radiusCard, 8)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductImage(product: product, repo: repo),
                  if (product.soldOut)
                    Container(
                      color: Colors.black.withValues(alpha: .48),
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: -.15,
                        child: const Pill(
                          color: ink,
                          child: Text(
                            'Habis',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: title.copyWith(
                    fontSize: 14,
                    height: 1.15,
                    color: inkOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        rupiah(product.price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFD9541E),
                        ),
                      ),
                    ),
                    Text(
                      product.soldOut ? 'Kosong' : 'Tersedia',
                      style: small.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: product.soldOut ? danger : mint,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.qty,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
  });
  final int qty;
  final bool canAdd;
  final VoidCallback onAdd, onRemove;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFFEDF1FF),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Bouncy(
          onTap: onRemove,
          child: const Padding(
            padding: EdgeInsets.all(6),
            child: Text(
              '–',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: blue,
              ),
            ),
          ),
        ),
        TweenAnimationBuilder<double>(
          key: ValueKey(qty),
          tween: Tween(begin: 1.5, end: 1),
          duration: const Duration(milliseconds: 400),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: Text(
            '$qty',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
        Bouncy(
          onTap: canAdd ? onAdd : null,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: SpotIcon(
              Glyph.plus,
              size: 16,
              color: canAdd ? blue : muted,
              tint: false,
            ),
          ),
        ),
      ],
    ),
  );
}

// ---------- Keranjang dan checkout ----------

Future<void> openCart(BuildContext context, SpotsRepository repo) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CartSheet(repo: repo),
    );

class CartSheet extends StatefulWidget {
  const CartSheet({super.key, required this.repo});
  final SpotsRepository repo;
  @override
  State<CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<CartSheet> {
  final address = TextEditingController();
  final note = TextEditingController();
  late String fulfillment = cart.store?.pickup ?? true ? 'ambil' : 'kirim';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    address.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> checkout() async {
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      if (widget.repo.userId == null) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final shop = cart.store!;
      final id = await widget.repo.placeOrder(
        cart: cart,
        fulfillment: fulfillment,
        address: address.text,
        note: note.text,
      );
      cart.clear();
      GameState.instance.track('order');
      if (!mounted) return;
      final navigator = Navigator.of(context);
      navigator.pop();
      await showCelebration(
        navigator.context,
        title: 'Pesanan\nterkirim!',
        subtitle: 'Tunggu ${shop.name} menerima pesananmu.',
        color: mint,
        badge: const Mascot(
          kind: MascotKind.tote,
          size: 170,
          mood: MascotMood.laugh,
          wave: true,
        ),
      );
      if (navigator.mounted) {
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => OrderPage(repo: widget.repo, orderId: id),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => error = friendlyError(e));
      final shop = cart.store;
      if (shop != null) {
        try {
          cart.refreshProducts(await widget.repo.products(shop.id));
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) {
      final shop = cart.store;
      if (shop == null || cart.lines.isEmpty) {
        return const SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: EmptyState(
              title: 'Keranjang\nmasih kosong.',
              mood: PikoMood.sleepy,
              kind: MascotKind.tote,
            ),
          ),
        );
      }
      final fee = fulfillment == 'kirim' ? shop.deliveryFee : 0;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .86,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Keranjang', style: display(30)),
                      Text(shop.name, style: small),
                      const SizedBox(height: 14),
                      for (final line in cart.lines.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: SizedBox.square(
                                  dimension: 54,
                                  child: ProductImage(
                                    product: line.product,
                                    repo: widget.repo,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.product.name,
                                      style: title.copyWith(fontSize: 15),
                                    ),
                                    Text(
                                      rupiah(line.product.price),
                                      style: small,
                                    ),
                                  ],
                                ),
                              ),
                              _Stepper(
                                qty: line.qty,
                                canAdd: line.qty < line.product.stock,
                                onAdd: () => cart.add(shop, line.product),
                                onRemove: () => cart.remove(line.product.id),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (shop.pickup)
                            Expanded(
                              child: _Choice(
                                glyph: Glyph.store,
                                label: 'Ambil',
                                sub: 'Gratis',
                                active: fulfillment == 'ambil',
                                onTap: () =>
                                    setState(() => fulfillment = 'ambil'),
                              ),
                            ),
                          if (shop.pickup && shop.delivery)
                            const SizedBox(width: 10),
                          if (shop.delivery)
                            Expanded(
                              child: _Choice(
                                glyph: Glyph.route,
                                label: 'Kirim',
                                sub: shop.deliveryFee == 0
                                    ? 'Gratis'
                                    : rupiah(shop.deliveryFee),
                                active: fulfillment == 'kirim',
                                onTap: () =>
                                    setState(() => fulfillment = 'kirim'),
                              ),
                            ),
                        ],
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        child: fulfillment == 'kirim'
                            ? Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: TextField(
                                  controller: address,
                                  maxLength: 300,
                                  minLines: 2,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    hintText: 'Alamat lengkap pengiriman',
                                    counterText: '',
                                  ),
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: note,
                        maxLength: 300,
                        decoration: const InputDecoration(
                          hintText: 'Catatan buat toko (opsional)',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SummaryRow('Subtotal', rupiah(cart.subtotal)),
                      if (fulfillment == 'kirim')
                        _SummaryRow('Ongkir', rupiah(fee)),
                      const Divider(height: 22, color: line, thickness: 2),
                      _SummaryRow(
                        'Total',
                        rupiah(cart.subtotal + fee),
                        strong: true,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Total akhir dicek ulang oleh toko. Bayar setelah pesanan diterima.',
                        style: TextStyle(
                          color: muted,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: error == null
                            ? const SizedBox(width: double.infinity)
                            : Notice(error!),
                      ),
                      const SizedBox(height: 14),
                      Chunky(
                        expand: true,
                        color: coral,
                        onTap: busy ? null : checkout,
                        child: Text(busy ? 'Mengirim…' : 'Pesan sekarang'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.glyph,
    required this.label,
    required this.sub,
    required this.active,
    required this.onTap,
  });
  final Glyph glyph;
  final String label, sub;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: active,
    button: true,
    child: Bouncy(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFEDF1FF) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? piko : line, width: 2.4),
        ),
        child: Row(
          children: [
            SpotIcon(glyph, size: 26, accent: active ? yellow : line),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: title.copyWith(fontSize: 15),
                  ),
                  Text(
                    sub,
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
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.strong = false});
  final String label, value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: strong ? title : small.copyWith(color: ink),
          ),
        ),
        const SizedBox(width: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: strong
                ? display(22)
                : const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    ),
  );
}

// ---------- Pesanan ----------

Color statusColor(String status) => switch (status) {
  'menunggu' => caramel,
  'diterima' || 'diproses' => piko,
  'siap' => grape,
  'selesai' => mint,
  _ => danger,
};

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final bg = statusColor(status);
    return Pill(
      color: bg,
      child: Text(
        orderStatusLabel[status] ?? status,
        style: TextStyle(color: foregroundOn(bg)),
      ),
    );
  }
}

class OrderTile extends StatelessWidget {
  const OrderTile({
    super.key,
    required this.order,
    required this.onTap,
    this.seller = false,
  });
  final StoreOrder order;
  final VoidCallback onTap;
  final bool seller;

  @override
  Widget build(BuildContext context) => Bouncy(
    scale: .97,
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: line),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusColor(order.status),
              borderRadius: BorderRadius.circular(16),
            ),
            child: SpotIcon(
              Glyph.receipt,
              size: 24,
              color: foregroundOn(statusColor(order.status)),
              tint: false,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  seller ? order.buyerName : order.storeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: title.copyWith(fontSize: 15.5),
                ),
                Text(
                  '${order.itemCount} barang · ${rupiah(order.total)}',
                  style: small.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusChip(order.status),
              if (!order.closed && order.status != 'menunggu') ...[
                const SizedBox(height: 4),
                Text(
                  paymentStatusLabel[order.paymentStatus] ?? '',
                  style: small.copyWith(fontSize: 11),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );
}

class OrderPage extends StatefulWidget {
  const OrderPage({super.key, required this.repo, required this.orderId});
  final SpotsRepository repo;
  final String orderId;
  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  StoreOrder? order;
  String? error;
  bool busy = false;

  Timer? poll;

  @override
  void initState() {
    super.initState();
    load();
    poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (order != null && !order!.closed && !busy) load();
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final before = order?.status;
      final found = await widget.repo.order(widget.orderId);
      if (before != null && before != found.status && mounted) {
        HapticFeedback.mediumImpact();
        message(context, 'Status: ${orderStatusLabel[found.status]}');
      }
      if (mounted) setState(() => order = found);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  Future<void> act(String action) async {
    setState(() => busy = true);
    try {
      await widget.repo.orderAction(widget.orderId, action);
      await load();
      if (mounted && action == 'report_payment') {
        message(context, 'Sip, toko akan cek pembayaranmu.');
      }
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Scaffold(
      backgroundColor: pale,
      body: SafeArea(
        child: o == null
            ? Center(
                child: error == null
                    ? const Piko(size: 100, mood: PikoMood.wow)
                    : EmptyState(
                        title: error!,
                        action: 'Coba lagi',
                        onAction: load,
                      ),
              )
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                GlassButton(
                                  glyph: Glyph.back,
                                  label: 'Kembali',
                                  onTap: () => Navigator.maybePop(context),
                                ),
                                const Spacer(),
                                StatusChip(o.status),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Text(o.storeName, style: display(30)),
                                ),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 350),
                                  transitionBuilder: (child, a) =>
                                      ScaleTransition(scale: a, child: child),
                                  child: Mascot(
                                    key: ValueKey(o.status),
                                    size: 76,
                                    kind: switch (o.status) {
                                      'menunggu' => MascotKind.jojo,
                                      'selesai' => MascotKind.cici,
                                      'ditolak' ||
                                      'dibatalkan' => MascotKind.piko,
                                      _ => MascotKind.tote,
                                    },
                                    mood: switch (o.status) {
                                      'menunggu' => MascotMood.sleepy,
                                      'selesai' => MascotMood.love,
                                      'ditolak' ||
                                      'dibatalkan' => MascotMood.wow,
                                      'siap' => MascotMood.laugh,
                                      _ => MascotMood.happy,
                                    },
                                    wave: o.status == 'siap',
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              o.fulfillment == 'kirim'
                                  ? 'Dikirim ke ${o.address}'
                                  : 'Ambil di lokasi',
                              style: small,
                            ),
                            const SizedBox(height: 18),
                            OrderTimeline(order: o),
                            const SizedBox(height: 18),
                            _receipt(o),
                            const SizedBox(height: 14),
                            if (o.status == 'ditolak')
                              Notice('Ditolak: ${o.rejectReason ?? '-'}')
                            else if (o.status == 'diterima' &&
                                o.paymentStatus != 'lunas')
                              _payment(o),
                            if (o.status == 'menunggu') ...[
                              const SizedBox(height: 8),
                              Chunky(
                                expand: true,
                                color: Colors.white,
                                edge: line,
                                border: line,
                                onTap: busy ? null : () => act('cancel'),
                                child: const Text(
                                  'Batalkan pesanan',
                                  style: TextStyle(color: danger),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _receipt(StoreOrder o) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: line),
    ),
    child: Column(
      children: [
        for (final item in o.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text(
                  '${item.qty}×',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: blue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  rupiah(item.unitPrice * item.qty),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        const Divider(height: 20, color: line, thickness: 2),
        _SummaryRow('Subtotal', rupiah(o.subtotal)),
        if (o.shippingFee > 0) _SummaryRow('Ongkir', rupiah(o.shippingFee)),
        _SummaryRow('Total', rupiah(o.total), strong: true),
        if (o.note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Catatan: ${o.note}', style: small),
          ),
        ],
      ],
    ),
  );

  Widget _payment(StoreOrder o) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFFEDF1FF),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cara bayar', style: display(22)),
        const SizedBox(height: 6),
        SelectableText(
          o.paymentInfo.isEmpty ? 'Tanya toko lewat kontaknya.' : o.paymentInfo,
          style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4),
        ),
        const SizedBox(height: 4),
        Text('Bayar tepat ${rupiah(o.total)}.', style: small),
        const SizedBox(height: 14),
        if (o.paymentStatus == 'belum')
          Chunky(
            expand: true,
            color: piko,
            onTap: busy ? null : () => act('report_payment'),
            child: const Text('Aku sudah bayar'),
          )
        else
          const Row(
            children: [
              Piko(size: 44, mood: PikoMood.wink, kind: MascotKind.tote),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Toko lagi cek pembayaranmu.',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.order});
  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final stopped = const ['ditolak', 'dibatalkan'].contains(order.status);
    final reached = stopped ? 0 : orderSteps.indexOf(order.status);
    const labels = ['Dikirim', 'Diterima', 'Diproses', 'Siap', 'Selesai'];
    return Row(
      children: [
        for (var i = 0; i < orderSteps.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: i <= reached ? 1 : 0),
                  duration: Duration(milliseconds: 400 + i * 120),
                  curve: Curves.elasticOut,
                  builder: (_, v, _) => Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        const Color(0xFFE2E6F5),
                        stopped ? danger : mint,
                        v,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Transform.scale(
                      scale: .6 + v * .4,
                      child: const SpotIcon(
                        Glyph.check,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: i <= reached ? ink : muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Daftar pesanan pembeli, dipakai di Profil.
class MyOrders extends StatefulWidget {
  const MyOrders({super.key, required this.repo});
  final SpotsRepository repo;
  @override
  State<MyOrders> createState() => _MyOrdersState();
}

class _MyOrdersState extends State<MyOrders> {
  late Future<List<StoreOrder>> orders = widget.repo.myOrders();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<StoreOrder>>(
    future: orders,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Notice(
          friendlyError(snapshot.error!),
          onRetry: () => setState(() => orders = widget.repo.myOrders()),
        );
      }
      if (!snapshot.hasData) {
        return const Shimmer(
          child: Column(
            children: [
              Bone(height: 76, radius: 24),
              SizedBox(height: 10),
              Bone(height: 76, radius: 24),
            ],
          ),
        );
      }
      if (snapshot.data!.isEmpty) {
        return const EmptyState(
          title: 'Belum ada\npesanan.',
          mood: PikoMood.sleepy,
          kind: MascotKind.tote,
        );
      }
      return Column(
        children: [
          for (final (i, order) in snapshot.data!.indexed)
            Rise(
              index: i,
              child: OrderTile(
                order: order,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          OrderPage(repo: widget.repo, orderId: order.id),
                    ),
                  );
                  if (mounted) setState(() => orders = widget.repo.myOrders());
                },
              ),
            ),
        ],
      );
    },
  );
}
