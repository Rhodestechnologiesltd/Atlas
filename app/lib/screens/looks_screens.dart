import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/reel_api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'nav.dart';
import 'portrait_screens.dart';

Future<LookCatalog>? _looksCache;
Future<LookCatalog> loadLooks({bool refresh = false}) {
  if (refresh || _looksCache == null) {
    _looksCache = ReelApi().looks();
    _looksCache!.catchError((Object _) {
      _looksCache = null;
      return LookCatalog.fromJson(const {'looks': []});
    });
  }
  return _looksCache!;
}

/// 112 AI looks for men, women and kids. Pick one, add a selfie, meet the new you.
class LooksTab extends StatefulWidget {
  const LooksTab({super.key});

  @override
  State<LooksTab> createState() => _LooksTabState();
}

class _LooksTabState extends State<LooksTab> {
  String _group = 'men';
  late Future<LookCatalog> _f = loadLooks();

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: FutureBuilder<LookCatalog>(
          future: _f,
          builder: (context, snap) {
            final looks = snap.data?.looks ?? const <Look>[];
            final mine = looks.where((l) => l.group == _group).toList();
            final featured = mine.where((l) => l.isNew).firstOrNull ?? mine.firstOrNull;
            int count(String g) => looks.where((l) => l.group == g).length;
            return CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 14, 22, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('AI looks', style: AtText.title),
                    SizedBox(height: 2),
                    Text('112 looks · pick one, add a selfie, meet the new you', style: AtText.goldNote),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Glass(
                    padding: const EdgeInsets.all(4),
                    radius: 15,
                    child: Row(children: [
                      for (final (id, label) in const [('men', 'Men'), ('women', 'Women'), ('kids', 'Kids')])
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Haptics.tileTap();
                              setState(() => _group = id);
                            },
                            child: AnimatedContainer(
                              duration: AtMotion.medium,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: _group == id ? const LinearGradient(colors: [AtColors.aqua, AtColors.teal]) : null,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text('$label ${count(id) > 0 ? count(id) : ''}',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _group == id ? AtColors.onTeal : AtColors.textLo)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
              if (snap.connectionState != ConnectionState.done)
                const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(60), child: Center(child: FlameGlyph(size: 48))))
              else if (looks.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(children: [
                      const Text("Couldn't reach the studio to load the looks.", textAlign: TextAlign.center, style: AtText.body),
                      const SizedBox(height: 12),
                      GhostButton(label: 'Try again', expand: false, onTap: () => setState(() => _f = loadLooks(refresh: true))),
                    ]),
                  ),
                )
              else ...[
                if (featured != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: PopIn(key: ValueKey(featured.id), child: _Featured(look: featured)),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: 0.62),
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => PopIn(key: ValueKey(mine[i].id), delay: Duration(milliseconds: 40 * (i % 12)), child: _LookTile(look: mine[i])),
                      childCount: mine.length,
                    ),
                  ),
                ),
              ],
            ]);
          },
        ),
      );
}

class _Featured extends StatelessWidget {
  const _Featured({required this.look});
  final Look look;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => fadeTo(context, LookScreen(look: look)),
        child: Container(
          height: 180,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AtColors.teal.withValues(alpha: 0.5)),
            boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.25), blurRadius: 30)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Row(children: [
              Expanded(
                child: Container(
                  color: const Color(0xFF06100D),
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AtColors.teal, borderRadius: BorderRadius.circular(7)),
                      child: const Text('LOOK OF THE WEEK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AtColors.onTeal, letterSpacing: 0.6)),
                    ),
                    const SizedBox(height: 8),
                    Text(look.name, style: AtText.titleSmall.copyWith(fontSize: 22)),
                    const SizedBox(height: 4),
                    Text('You, as ${look.scene}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AtText.small.copyWith(fontSize: 11)),
                    const Spacer(),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(gradient: const LinearGradient(colors: [AtColors.aqua, AtColors.teal]), borderRadius: BorderRadius.circular(11)),
                      child: const Center(widthFactor: 1, child: Text('Try it', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AtColors.onTeal))),
                    ),
                  ]),
                ),
              ),
              SizedBox(width: 140, child: Sparkles(child: LookCover(look: look))),
            ]),
          ),
        ),
      );
}

class _LookTile extends StatelessWidget {
  const _LookTile({required this.look});
  final Look look;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: look.name,
        child: GestureDetector(
          onTap: () => fadeTo(context, LookScreen(look: look)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: AtColors.stroke)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Stack(fit: StackFit.expand, children: [
                    LookCover(look: look),
                    if (look.pro) const Positioned(left: 6, top: 6, child: ProBadge(small: true)) else if (look.isNew) const Positioned(left: 6, top: 6, child: NewBadge()),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(look.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5)),
          ]),
        ),
      );
}

/// One look: add a selfie (camera or library), choose how many versions, confirm consent, brew.
class LookScreen extends StatefulWidget {
  const LookScreen({super.key, required this.look, this.selfie});
  final Look look;
  final String? selfie; // reuse a selfie from a previous look

  @override
  State<LookScreen> createState() => _LookScreenState();
}

class _LookScreenState extends State<LookScreen> with SingleTickerProviderStateMixin {
  late String? _selfie = widget.selfie;
  int _count = 4;
  bool _consent = false;
  late final _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  Look get look => widget.look;
  bool get _kids => look.group == 'kids';

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, maxWidth: 2000, imageQuality: 92, preferredCameraDevice: CameraDevice.front);
    if (f == null || !mounted) return;
    setState(() => _selfie = f.path);
  }

  void _choose() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AtColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.photo_camera_front_rounded, color: AtColors.teal),
              title: const Text('Take a selfie'),
              onTap: () {
                Navigator.pop(c);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AtColors.teal),
              title: const Text('Choose from library'),
              onTap: () {
                Navigator.pop(c);
                _pick(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 8),
          ]),
        ),
      );

  Future<void> _brew() async {
    final s = Session.instance;
    final enforced = s.account?.enforced ?? false;
    if (enforced && look.pro && !s.isPro) {
      final ok = await goPro(context, reason: '${look.name} is part of AtLast Pro');
      if (!ok || !mounted) return;
    }
    if (enforced && _count > 4 && !s.isStudio) {
      final ok = await goPro(context, reason: '8 versions at once is part of AtLast Studio');
      if (!ok || !mounted || !Session.instance.isStudio) return;
    }
    final left = Session.instance.account?.picturesAvailable;
    if (enforced && left != null && left < _count) {
      final reason = left == 0
          ? (s.isPro ? "You've used this month's AI pictures. Add a pack or move up to Studio." : "You've used your free AI pictures this month.")
          : 'You have $left AI picture${left == 1 ? '' : 's'} left. Choose fewer versions, or add more.';
      if (left > 0) {
        toast(context, reason);
        return;
      }
      final ok = await goPro(context, reason: reason);
      if (!ok || !mounted) return;
    }
    fadeTo(context, PortraitBrewingScreen(look: look, selfie: _selfie!, count: _count, consent: _consent), replace: true);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final card = (w - 40 - 26) / 2;
    final acc = Session.instance.account;
    return ForestScaffold(
      child: SafeArea(
        child: Column(children: [
          TopBar(title: look.name, subtitle: '${look.group[0].toUpperCase()}${look.group.substring(1)} · ${look.scene}', onBack: () => Navigator.of(context).pop()),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), physics: const BouncingScrollPhysics(), children: [
              Row(children: [
                Column(children: [
                  Sparkles(
                    child: Container(
                      width: card,
                      height: card * 4 / 3,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AtColors.gold.withValues(alpha: 0.6)),
                        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 14))],
                      ),
                      child: ClipRRect(borderRadius: BorderRadius.circular(15), child: LookCover(look: look)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('The look', style: AtText.small),
                ]),
                const SizedBox(width: 6),
                const Expanded(child: Center(child: Text('+', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AtColors.teal)))),
                const SizedBox(width: 6),
                Column(children: [
                  GestureDetector(
                    onTap: _choose,
                    child: Container(
                      width: card,
                      height: card * 4 / 3,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AtColors.aqua.withValues(alpha: 0.55), width: 1.5),
                        color: AtColors.teal.withValues(alpha: 0.06),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child: _selfie == null
                            ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.add_a_photo_rounded, color: AtColors.aqua, size: 30),
                                SizedBox(height: 6),
                                Text('Add a selfie', style: TextStyle(fontWeight: FontWeight.w700, color: AtColors.aqua)),
                              ])
                            : AnimatedBuilder(
                                animation: _scan,
                                builder: (_, __) => Stack(fit: StackFit.expand, children: [
                                  Image.file(File(_selfie!), fit: BoxFit.cover),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    top: card * 4 / 3 * (0.08 + 0.8 * Curves.easeInOut.transform(_scan.value)),
                                    child: Container(height: 2, decoration: BoxDecoration(color: AtColors.aqua, boxShadow: [BoxShadow(color: AtColors.aqua.withValues(alpha: 0.8), blurRadius: 12, spreadRadius: 2)])),
                                  ),
                                ]),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_selfie == null ? 'Your selfie' : 'Your selfie · tap to change', style: AtText.small),
                ]),
              ]),
              const SizedBox(height: 16),
              Glass(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final t in const ['Face the camera', 'Good, even light', 'Just one person in the photo'])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(color: AtColors.teal, shape: BoxShape.circle),
                          child: const Icon(Icons.check_rounded, size: 13, color: AtColors.onTeal),
                        ),
                        const SizedBox(width: 8),
                        Text(t, style: AtText.label),
                      ]),
                    ),
                  const Text('Best results: face the camera, good light, no sunglasses or hats, just you in the photo.', style: AtText.small),
                  const SizedBox(height: 4),
                  const Text('Your selfie is used only to make this look, and is deleted from our studio within 24 hours.', style: AtText.small),
                ]),
              ),
              const SizedBox(height: 16),
              const Text('How many versions?', style: AtText.label),
              const SizedBox(height: 8),
              Row(children: [
                for (final n in const [1, 4, 8]) ...[
                  if (n != 1) const SizedBox(width: 8),
                  Expanded(
                    child: AtChip(label: '$n', selected: _count == n, pro: n == 8 && !Session.instance.isStudio, onTap: () => setState(() => _count = n)),
                  ),
                ],
              ]),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => setState(() => _consent = !_consent),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _consent ? AtColors.teal : AtColors.stroke)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedContainer(
                      duration: AtMotion.fast,
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: _consent ? AtColors.teal : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _consent ? AtColors.teal : AtColors.textLo, width: 1.5),
                      ),
                      child: _consent ? const Icon(Icons.check_rounded, size: 16, color: AtColors.onTeal) : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _kids
                            ? "I'm the parent or guardian of the child in this photo and I agree to the AI looks terms."
                            : "This is my photo, or I have the person's permission (no celebrities or public figures), and I agree to the AI looks terms.",
                        style: const TextStyle(fontSize: 12.5, height: 1.45, color: AtColors.textHi),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: TealButton(label: 'Brew my portrait', flame: true, onTap: _selfie == null || !_consent ? null : _brew),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              acc != null && acc.enforced && acc.picturesAvailable != null
                  ? 'Uses $_count of your ${acc.picturesAvailable} AI pictures left'
                  : (acc?.aiProvider == 'local' ? 'Preview mode: quick looks made on our studio' : 'Made by the AtLast AI'),
              style: AtText.small.copyWith(fontSize: 11),
            ),
          ),
        ]),
      ),
    );
  }
}
