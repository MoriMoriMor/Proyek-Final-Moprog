import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'profile_page.dart';
import 'seller_screens.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'ui/piko.dart';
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

  Future<void> _signInAdminLive() async {
    final emailCtrl = TextEditingController(text: 'admin@spots.id');
    final passCtrl = TextEditingController(text: 'admin123');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Masuk Akun Admin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Gunakan akun admin default (admin@spots.id / admin123). Pastikan migrasi 202612060002_admin_account.sql sudah dijalankan di Supabase SQL Editor.',
              style: small,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(hintText: 'Email admin'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'Kata sandi'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Masuk'),
          ),
        ],
      ),
    );
    final email = emailCtrl.text.trim();
    final pass = passCtrl.text;
    emailCtrl.dispose();
    passCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await widget.repo.signIn(email, pass);
      if (!mounted) return;
      await load();
      widget.onChanged?.call();
      if (!mounted) return;
      if (admin) {
        message(context, 'Masuk sebagai Admin.');
      } else {
        message(
          context,
          'Akun masuk, tetapi belum terdaftar di tabel public.app_admins.',
        );
      }
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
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
          style: display(24, color: inkOf(context)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final me = widget.repo.userId;
    return Scaffold(
      backgroundColor: bgOf(context),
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
                            trailing: SpotIcon(
                              Glyph.pencil,
                              size: 18,
                              color: mutedOf(context),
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
                          Divider(height: 1, color: lineOf(context)),
                          ListTile(
                            leading: const SpotIcon(
                              Glyph.flag,
                              size: 20,
                              accent: coral,
                            ),
                            title: const Text(
                              'Daftar blokir',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                            subtitle: const Text(
                              'Kelola pengguna yang kamu blokir.',
                            ),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BlockedUsersPage(
                                    repo: widget.repo,
                                    onChanged: widget.onChanged,
                                  ),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: lineOf(context)),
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
                        else if (widget.repo.isDemo)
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
                          )
                        else ...[
                          ListTile(
                            leading: const SpotIcon(
                              Glyph.shield,
                              size: 22,
                              accent: grape,
                            ),
                            title: const Text(
                              'Masuk sebagai Admin',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                            subtitle: const Text(
                              'Login dengan akun admin@spots.id (sandi: admin123).',
                            ),
                            onTap: _signInAdminLive,
                          ),
                          if (me != null) ...[
                            Divider(height: 1, color: lineOf(context)),
                            ListTile(
                              leading: const SpotIcon(
                                Glyph.share,
                                size: 19,
                                accent: piko,
                              ),
                              title: const Text(
                                'Salin User ID (untuk app_admins)',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                me,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () async {
                                await Clipboard.setData(ClipboardData(text: me));
                                if (context.mounted) {
                                  message(context, 'User ID disalin.');
                                }
                              },
                            ),
                          ],
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    ListenableBuilder(
                      listenable: AppPreferences.instance,
                      builder: (context, _) {
                        final prefs = AppPreferences.instance;
                        return _Section(
                          title: 'Tampilan & Preferensi',
                          children: [
                            SwitchListTile.adaptive(
                              value: prefs.darkMode,
                              activeTrackColor: piko,
                              title: const Text(
                                'Mode gelap',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                              subtitle: const Text(
                                'Tampilan gelap yang nyaman di malam hari.',
                              ),
                              onChanged: prefs.setDarkMode,
                            ),
                            Divider(height: 1, color: lineOf(context)),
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
                            Divider(height: 1, color: lineOf(context)),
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
        child: Text(
          title,
          style: small.copyWith(fontSize: 13, color: mutedOf(context)),
        ),
      ),
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: lineOf(context), width: 1.5),
          boxShadow: surfaceShadow,
        ),
        child: Material(
          color: cardOf(context),
          borderRadius: BorderRadius.circular(22.5),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    ],
  );
}

/// Halaman kelola daftar pengguna yang diblokir.
class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({
    super.key,
    required this.repo,
    this.onChanged,
  });

  final SpotsRepository repo;
  final VoidCallback? onChanged;

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  late Future<List<UserProfile>> _future = widget.repo.blockedUsers();

  void _reload() => setState(() => _future = widget.repo.blockedUsers());

  Future<void> _unblock(UserProfile u) async {
    try {
      await widget.repo.setBlocked(u.id, false);
      if (!mounted) return;
      _reload();
      widget.onChanged?.call();
      message(
        context,
        '${u.username.isNotEmpty ? '@${u.username}' : u.displayName} dibuka blokirnya.',
      );
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: bgOf(context),
    appBar: AppBar(
      title: Text(
        'Daftar blokir',
        style: display(22, color: inkOf(context)),
      ),
    ),
    body: FutureBuilder<List<UserProfile>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Notice(friendlyError(snap.error!), onRetry: _reload),
          );
        }
        if (!snap.hasData) {
          return const Center(child: SpotsLogoLoader(compact: true));
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return const EmptyState(
            title: 'Belum ada yang diblokir.',
            mood: PikoMood.happy,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final u = list[i];
            return Container(
              decoration: BoxDecoration(
                color: cardOf(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: lineOf(context)),
              ),
              child: ListTile(
                leading: Avatar(
                  u.displayName,
                  size: 40,
                  url: widget.repo.avatarUrl(u.avatarPath),
                ),
                title: Text(
                  u.displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: inkOf(context),
                  ),
                ),
                subtitle: Text(
                  u.username.isEmpty ? u.id : '@${u.username}',
                  style: small.copyWith(color: mutedOf(context)),
                ),
                trailing: TextButton(
                  onPressed: () => _unblock(u),
                  child: const Text(
                    'Buka blokir',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: piko,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
