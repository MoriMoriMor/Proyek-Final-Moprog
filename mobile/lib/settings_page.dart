import 'package:flutter/material.dart';

import 'profile_page.dart';
import 'seller_screens.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'ui/preferences.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> openSettings(
  BuildContext context,
  SpotsRepository repo, {
  VoidCallback? onChanged,
  VoidCallback? onSignOut,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) =>
        SettingsPage(repo: repo, onChanged: onChanged, onSignOut: onSignOut),
  ),
);

/// Halaman Pengaturan: akun, admin ACC toko, preferensi animasi, dan privasi.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.repo,
    this.onChanged,
    this.onSignOut,
  });

  final SpotsRepository repo;
  final VoidCallback? onChanged, onSignOut;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  UserProfile? profile;
  bool admin = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final results = await Future.wait([
        widget.repo.myProfile(),
        widget.repo.isAdmin(),
      ]);
      if (!mounted) return;
      setState(() {
        profile = results[0] as UserProfile?;
        admin = results[1] as bool;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _signInAdminDemo() async {
    await widget.repo.signIn('admin@spots.id', 'admin123');
    if (!mounted) return;
    await load();
    widget.onChanged?.call();
    if (mounted) message(context, 'Masuk sebagai Admin ACC Toko.');
  }

  Widget _topHeader() => Row(
    children: [
      GlassButton(
        glyph: Glyph.back,
        label: 'Kembali',
        onTap: () => Navigator.maybePop(context),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          'Pengaturan',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: display(24),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final me = widget.repo.userId;
    return Scaffold(
      backgroundColor: pale,
      body: ScrollRevealShell(
        maxWidth: 680,
        header: _topHeader(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, top + 10, 16, 40),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _topHeader(),
                    const SizedBox(height: 18),
                    _Section(
                      title: 'Akun',
                      children: [
                        if (me == null) ...[
                          ListTile(
                            leading: const SpotIcon(
                              Glyph.face,
                              size: 22,
                              accent: piko,
                            ),
                            title: const Text(
                              'Masuk / Daftar akun',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                            subtitle: const Text(
                              'Aktifkan level, posting spot, komentar, dan transaksi.',
                            ),
                            onTap: () async {
                              await openAuth(context, widget.repo);
                              await load();
                              widget.onChanged?.call();
                            },
                          ),
                        ] else ...[
                          ListTile(
                            leading: Avatar(
                              profile?.displayName ?? widget.repo.displayName,
                              size: 40,
                              url: widget.repo.avatarUrl(profile?.avatarPath),
                            ),
                            title: Text(
                              profile?.displayName ?? widget.repo.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if ((profile?.username ?? '').isNotEmpty)
                                  '@${profile!.username}',
                                if (widget.repo.email.isNotEmpty)
                                  widget.repo.email,
                              ].join(' · '),
                            ),
                            trailing: const SpotIcon(
                              Glyph.pencil,
                              size: 18,
                              color: muted,
                              tint: false,
                            ),
                            onTap: profile == null
                                ? null
                                : () async {
                                    final saved =
                                        await showModalBottomSheet<bool>(
                                          context: context,
                                          isScrollControlled: true,
                                          builder: (_) => EditProfileSheet(
                                            repo: widget.repo,
                                            profile: profile!,
                                          ),
                                        );
                                    if (saved == true) {
                                      await load();
                                      widget.onChanged?.call();
                                    }
                                  },
                          ),
                          const Divider(height: 1, color: line),
                          ListTile(
                            leading: const SpotIcon(
                              Glyph.exit,
                              size: 20,
                              color: danger,
                              tint: false,
                            ),
                            title: const Text(
                              'Keluar akun',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: danger,
                              ),
                            ),
                            onTap: () async {
                              final nav = Navigator.of(context);
                              if (widget.onSignOut != null) {
                                widget.onSignOut!();
                              } else {
                                await widget.repo.signOut();
                              }
                              if (mounted) nav.maybePop();
                            },
                          ),
                        ],
                      ],
                    ),
                    if (admin || widget.repo.isDemo) ...[
                      const SizedBox(height: 14),
                      _Section(
                        title: 'Admin Toko',
                        children: [
                          if (admin)
                            ListTile(
                              leading: const SpotIcon(
                                Glyph.shield,
                                size: 22,
                                accent: grape,
                              ),
                              title: const Text(
                                'ACC Pengajuan Toko',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Setujui atau tolak toko baru yang mendaftar.',
                              ),
                              trailing: const Pill(
                                color: Color(0xFFF1ECFF),
                                child: Text(
                                  'Admin',
                                  style: TextStyle(color: grape),
                                ),
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AdminReviewPage(repo: widget.repo),
                                ),
                              ),
                            )
                          else
                            ListTile(
                              leading: const SpotIcon(
                                Glyph.shield,
                                size: 22,
                                accent: grape,
                              ),
                              title: const Text(
                                'Masuk akun Admin (Demo)',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Gunakan admin@spots.id untuk review & ACC toko.',
                              ),
                              onTap: _signInAdminDemo,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    ListenableBuilder(
                      listenable: AppPreferences.instance,
                      builder: (context, _) {
                        final prefs = AppPreferences.instance;
                        return _Section(
                          title: 'Tampilan & Preferensi',
                          children: [
                            SwitchListTile.adaptive(
                              value: prefs.reduceMotion,
                              activeTrackColor: piko,
                              title: const Text(
                                'Kurangi animasi',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Tenangkan transisi layar dan efek bergerak.',
                              ),
                              onChanged: prefs.setReduceMotion,
                            ),
                            const Divider(height: 1, color: line),
                            SwitchListTile.adaptive(
                              value: prefs.compactFeed,
                              activeTrackColor: piko,
                              title: const Text(
                                'Mode ringkas',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Tampilkan kartu lebih padat saat menjelajah.',
                              ),
                              onChanged: prefs.setCompactFeed,
                            ),
                            const Divider(height: 1, color: line),
                            SwitchListTile.adaptive(
                              value: prefs.notificationsEnabled,
                              activeTrackColor: piko,
                              title: const Text(
                                'Notifikasi aktivitas',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Info balasan komentar dan status pesanan.',
                              ),
                              onChanged: prefs.setNotificationsEnabled,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _Section(
                      title: 'Tentang',
                      children: [
                        ListTile(
                          leading: const SpotIcon(
                            Glyph.sparkle,
                            size: 20,
                            accent: yellow,
                          ),
                          title: const Text(
                            'Spots App',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          subtitle: Text(
                            loading
                                ? 'Memeriksa sesi…'
                                : widget.repo.isDemo
                                ? 'Versi 1.0 · Mode Demo Lokal'
                                : 'Versi 1.0 · Terhubung ke Server',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
        child: Text(title, style: small.copyWith(fontSize: 13)),
      ),
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: line, width: 1.5),
          boxShadow: surfaceShadow,
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22.5),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    ],
  );
}
