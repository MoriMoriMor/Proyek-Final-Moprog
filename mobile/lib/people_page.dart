import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game.dart';
import 'profile_page.dart';
import 'settings_page.dart';
import 'spot.dart';
import 'spot_views.dart';
import 'spots_repository.dart';
import 'ui/motion.dart';
import 'ui/piko.dart';
import 'ui/spot_icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> openPeople(BuildContext context, SpotsRepository repo) =>
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PeoplePage(repo: repo)),
    );

/// Tombol ikuti yang langsung berubah dan memantul.
class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    required this.repo,
    required this.userId,
    required this.following,
    this.compact = false,
  });
  final SpotsRepository repo;
  final String userId;
  final bool following;
  final bool compact;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool on = widget.following;

  @override
  void didUpdateWidget(FollowButton old) {
    super.didUpdateWidget(old);
    if (old.following != widget.following) on = widget.following;
  }

  Future<void> toggle() async {
    if (widget.repo.userId == null) {
      await openAuth(context, widget.repo);
      if (widget.repo.userId == null) return;
    }
    final next = !on;
    HapticFeedback.mediumImpact();
    setState(() => on = next);
    try {
      await widget.repo.setFollow(widget.userId, next);
      if (next) GameState.instance.track('follow');
    } catch (e) {
      if (!mounted) return;
      setState(() => on = !next);
      message(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Bouncy(
    onTap: toggle,
    scale: .9,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 12 : 16,
        vertical: widget.compact ? 7 : 9,
      ),
      decoration: BoxDecoration(
        color: on ? cardOf(context) : coral,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: on ? lineOf(context) : edgeOf(coral),
          width: 2,
        ),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: Text(
          on ? 'Mengikuti' : 'Ikuti',
          key: ValueKey(on),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: widget.compact ? 12.5 : 13.5,
            color: on ? inkOf(context) : Colors.white,
          ),
        ),
      ),
    ),
  );
}

/// Pencarian dan saran teman yang bisa dipakai mandiri atau di dalam halaman
/// Jelajah terpadu.
class PeopleSearchList extends StatefulWidget {
  const PeopleSearchList({
    super.key,
    required this.repo,
    required this.controller,
    this.shrinkWrap = false,
  });

  final SpotsRepository repo;
  final TextEditingController controller;
  final bool shrinkWrap;

  @override
  State<PeopleSearchList> createState() => _PeopleSearchListState();
}

class _PeopleSearchListState extends State<PeopleSearchList> {
  Timer? debounce;
  List<UserProfile> suggested = [], results = [];
  Set<String> following = {};
  bool loading = true, searching = false;
  String lastQuery = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    loadSuggested();
    final initial = widget.controller.text;
    if (initial.trim().length >= 2) {
      lastQuery = initial;
      search(initial);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    debounce?.cancel();
    super.dispose();
  }

  void _onControllerChanged() {
    final value = widget.controller.text;
    if (value == lastQuery) return;
    lastQuery = value;
    setState(() {});
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () => search(value));
  }

  Future<void> loadSuggested() async {
    try {
      final found = await widget.repo.suggestedUsers(limit: 12);
      if (mounted) setState(() => suggested = found);
    } catch (_) {
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> search(String value) async {
    if (value.trim().length < 2) {
      if (mounted) setState(() => results = []);
      return;
    }
    setState(() => searching = true);
    try {
      final found = await widget.repo.searchUsers(value);
      final follows = await widget.repo.followingAmong([
        for (final p in found) p.id,
      ]);
      if (!mounted || widget.controller.text != value) return;
      setState(() {
        results = found;
        following = {...following, ...follows};
      });
    } catch (e) {
      if (mounted) message(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Widget _personRow(UserProfile person) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
    decoration: BoxDecoration(
      color: cardOf(context),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: lineOf(context)),
    ),
    child: UserRow(
      profile: person,
      repo: widget.repo,
      onTap: () => openProfile(context, widget.repo, person.id),
      trailing: person.id == widget.repo.userId
          ? null
          : FollowButton(
              repo: widget.repo,
              userId: person.id,
              following: following.contains(person.id),
              compact: true,
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final typing = widget.controller.text.trim().length >= 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (typing) ...[
          if (searching)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(minHeight: 2.5),
            ),
          if (results.isEmpty && !searching)
            const EmptyState(
              title: 'Belum ketemu.\nCoba nama lain?',
              mood: PikoMood.wow,
              kind: MascotKind.pino,
            )
          else
            for (final (i, person) in results.indexed)
              Rise(index: i, from: 10, child: _personRow(person)),
        ] else ...[
          Text('Saran teman', style: display(22, color: inkOf(context))),
          const SizedBox(height: 4),
          Text(
            'Orang yang aktif berbagi spot.',
            style: small.copyWith(color: mutedOf(context)),
          ),
          const SizedBox(height: 12),
          if (loading)
            const Shimmer(
              child: Column(
                children: [
                  Bone(height: 64),
                  SizedBox(height: 8),
                  Bone(height: 64),
                ],
              ),
            )
          else if (suggested.isEmpty)
            const EmptyState(
              title: 'Kamu sudah\nmengikuti semuanya!',
              mood: PikoMood.love,
              kind: MascotKind.cici,
            )
          else
            for (final (i, person) in suggested.indexed)
              Rise(index: i, from: 10, child: _personRow(person)),
        ],
      ],
    );
  }
}

/// Cari teman dan lihat saran orang untuk diikuti.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key, required this.repo});
  final SpotsRepository repo;
  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  final query = TextEditingController();

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final header = Row(
      children: [
        GlassButton(
          glyph: Glyph.back,
          label: 'Kembali',
          onTap: () => Navigator.maybePop(context),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text('Cari teman', style: display(24))),
      ],
    );
    return Scaffold(
      backgroundColor: pale,
      body: ScrollRevealShell(
        maxWidth: 640,
        header: header,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Cari teman',
                          style: display(30, color: inkOf(context)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: query,
                    autofocus: true,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: inkOf(context),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Nama atau @username',
                      fillColor: cardOf(context),
                      prefixIcon: const Padding(
                        padding: EdgeInsets.all(13),
                        child: SpotIcon(Glyph.search, size: 22, accent: yellow),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  PeopleSearchList(
                    repo: widget.repo,
                    controller: query,
                    shrinkWrap: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Panel bawah sidebar desktop: saran teman ringkas.
class RailExtras extends StatefulWidget {
  const RailExtras({super.key, required this.repo});
  final SpotsRepository repo;
  @override
  State<RailExtras> createState() => _RailExtrasState();
}

class _RailExtrasState extends State<RailExtras> {
  List<UserProfile> people = [];

  @override
  void initState() {
    super.initState();
    load();
    widget.repo.authChanges.listen((_) => load());
  }

  Future<void> load() async {
    try {
      final found = await widget.repo.suggestedUsers(limit: 3);
      if (mounted) setState(() => people = found);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (people.isNotEmpty) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                'Saran teman',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: inkOf(context),
                ),
              ),
            ),
            Bouncy(
              onTap: () => openPeople(context, widget.repo),
              child: Text(
                'Lihat semua',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                  color: isDark(context) ? const Color(0xFF8BB0FF) : blue,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final person in people)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Bouncy(
                  onTap: () => openProfile(context, widget.repo, person.id),
                  child: Avatar(
                    person.displayName,
                    size: 34,
                    url: widget.repo.avatarUrl(person.avatarPath),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => openProfile(context, widget.repo, person.id),
                    child: Text(
                      '@${person.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: inkOf(context),
                      ),
                    ),
                  ),
                ),
                FollowButton(
                  repo: widget.repo,
                  userId: person.id,
                  following: false,
                  compact: true,
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: 10),
      Bouncy(
        onTap: () => openSettings(context, widget.repo, onChanged: load),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: surface2Of(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: lineOf(context)),
          ),
          child: Row(
            children: [
              SpotIcon(
                Glyph.settings,
                size: 18,
                color: inkOf(context),
                accent: piko,
              ),
              const SizedBox(width: 8),
              Text(
                'Pengaturan',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  color: inkOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
